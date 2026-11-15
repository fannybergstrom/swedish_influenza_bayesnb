# Sampling, posterior summaries and weekly-grid residual diagnostics.
write_json_r <- function(x, path) jsonlite::write_json(x, path, pretty = TRUE, auto_unbox = TRUE, digits = 16, na = "null")

weekly_correlations <- function(dates, residual, max_lag = 8L) {
  do.call(rbind, lapply(seq_len(max_lag), function(k) {
    old <- match(as.character(as.Date(dates) - 7 * k), as.character(dates))
    keep <- which(!is.na(old))
    a <- residual[keep]; b <- residual[old[keep]]
    value <- if (length(keep) >= 3 && sd(a) > 0 && sd(b) > 0) cor(a, b) else NA_real_
    data.frame(lag_weeks = k, pairs = length(keep), correlation = value)
  }))
}

fit_bayesian_task <- function(prepared, model, task_dir, seed, chains = 4L,
                              parallel_chains = 4L, warmup = 1000L, samples = 1000L,
                              retain_draws = TRUE) {
  dir.create(task_dir, recursive = TRUE, showWarnings = FALSE)
  if (prepared$fallback) return(list(value = prepared$value, intervals = NULL,
                                    diagnostic = list(status = "persistence_fallback", n = prepared$n), alpha = NULL))
  d <- prepared$stan_data
  if (retain_draws) saveRDS(prepared, file.path(task_dir, "prepared-data.rds"))
  write_json_r(prior_predictive_check(prepared, seed), file.path(task_dir, "prior-predictive.json"))
  initial_mu <- exp(d$log_offset)
  alpha_start <- min(1, max(0.001, sum((d$y - initial_mu)^2 - initial_mu) / sum(initial_mu^2)))
  inits <- lapply(seq_len(chains), function(chain) list(intercept = 0, beta = rep(0, d$P),
                         log_alpha = log(alpha_start) + (chain - 2.5) * 0.1))
  for (attempt in 1:2) {
    actual_warmup <- if (attempt == 1) warmup else max(1000L, warmup)
    actual_samples <- if (attempt == 1) samples else max(2000L, samples)
    fit <- model$sample(data = d, chains = chains, parallel_chains = parallel_chains,
                         iter_warmup = actual_warmup, iter_sampling = actual_samples,
                         seed = seed, init = inits, adapt_delta = 0.95, max_treedepth = 12,
                         metric = "dense_e", step_size = 0.01, refresh = 0,
                         output_dir = task_dir, output_basename = paste0("draws-attempt", attempt),
                         sig_figs = 12, show_messages = FALSE)
    check <- sampling_diagnostics(fit)
    write.csv(check$parameter_summary, file.path(task_dir, "parameter-summary.csv"), row.names = FALSE)
    check$parameter_summary <- NULL
    check$attempt <- attempt; check$warmup <- actual_warmup; check$samples <- actual_samples
    write_json_r(check, file.path(task_dir, "diagnostics.json"))
    if (isTRUE(check$pass)) break
  }
  if (!isTRUE(check$pass)) stop(paste("Sampling diagnostics failed:", task_dir))
  draws <- fit$draws(variables = c("intercept", "beta", "log_alpha", "mu_forecast", "y_forecast", "alpha",
                                   "y_rep_mean", "y_rep_max", "y_rep_zero_fraction"), format = "matrix")
  q <- c(.025, .1, .25, .5, .75, .9, .975)
  intervals <- data.frame(probability = q,
                         mean_credible_quantile = as.numeric(quantile(draws[, "mu_forecast"], q)),
                         predictive_count_quantile = as.numeric(quantile(draws[, "y_forecast"], q, type = 1)))
  alpha <- as.numeric(quantile(draws[, "alpha"], c(.025,.5,.975)))
  write_json_r(list(observed_mean = mean(d$y), observed_zero_fraction = mean(d$y == 0), observed_max = max(d$y),
                   replicated_mean = quantile(draws[, "y_rep_mean"], c(.025,.5,.975)),
                   replicated_zero_fraction = quantile(draws[, "y_rep_zero_fraction"], c(.025,.5,.975)),
                   replicated_max = quantile(draws[, "y_rep_max"], c(.025,.5,.975)), posterior_alpha = alpha),
               file.path(task_dir, "posterior-predictive.json"))
  # Integrate training means/conditional variances in chunks, without storing an N-by-S CSV.
  means <- variances <- numeric(d$N)
  for (first in seq(1L, nrow(draws), by = 250L)) {
    idx <- first:min(nrow(draws), first + 249L)
    eta <- draws[idx, paste0("beta[", seq_len(d$P), "]"), drop = FALSE] %*% t(d$X)
    mu <- exp(sweep(sweep(eta, 1, draws[idx, "intercept"], "+"), 2, d$log_offset, "+"))
    means <- means + colSums(mu)
    variances <- variances + colSums(mu + sweep(mu^2, 1, draws[idx, "alpha"], "*"))
  }
  means <- means / nrow(draws); variances <- variances / nrow(draws)
  residual <- (d$y - means) / sqrt(variances)
  write.csv(data.frame(target_end_date = prepared$targets, observed = d$y, mean = means,
                       conditional_variance = variances, pearson_residual = residual),
            file.path(task_dir, "training-residuals.csv"), row.names = FALSE)
  write.csv(weekly_correlations(prepared$targets, residual), file.path(task_dir, "residual-correlations.csv"), row.names = FALSE)
  write_json_r(list(n = d$N, p = d$P, feature_names = prepared$feature_names,
                   target_range = as.character(range(prepared$targets))),
               file.path(task_dir, "design-summary.json"))
  if (!retain_draws) unlink(fit$output_files())
  check$status <- "passed"; check$n <- d$N
  list(value = mean(draws[, "mu_forecast"]), intervals = intervals, diagnostic = check, alpha = alpha)
}
