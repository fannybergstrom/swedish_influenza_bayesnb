# Bayesian seasonal NB2 forecasts. R data preparation and CmdStanR inference.

LOCATIONS <- c("SE", "SE-M", "SE-O")
BAYES_MODEL_ID <- "bergstrom-bayesNB"
BAYES_MODEL_VERSION <- "1.0.0"
DEFAULT_PRIORS <- list(intercept_sd=1,beta_sd=1/sqrt(10),log_alpha_mean=log(0.1),log_alpha_sd=1.5)
is_sunday <- function(d) as.integer(format(as.Date(d), "%w")) == 0L

read_hub_table <- function(path, cutoff) {
  rows <- read.csv(path, stringsAsFactors = FALSE, na.strings = "",
                   colClasses = "character", check.names = FALSE)
  required <- c("location", "target_end_date", "value", "status")
  if (!all(required %in% names(rows))) stop("Missing target-data columns")
  rows$target_end_date <- as.Date(rows$target_end_date)
  if (anyNA(rows$target_end_date)) stop("Invalid observation dates")
  rows <- rows[rows$location %in% LOCATIONS & rows$target_end_date <= cutoff, , drop = FALSE]
  if (any(!is_sunday(rows$target_end_date))) stop("Observation dates must be Sundays")
  if (anyDuplicated(paste(rows$location, rows$target_end_date))) stop("Duplicate observations")
  available <- rows$status == "available"
  values <- suppressWarnings(as.numeric(rows$value[available]))
  if (any(!is.finite(values) | values < 0 | values != floor(values))) stop("Available counts must be finite non-negative integers")
  rows
}

load_round_r <- function(hub_root, reference, project_root = ".") {
  reference <- as.Date(reference)
  if (!is_sunday(reference)) stop("Reference date must be Sunday")
  cutoff <- reference - 7
  retrospective <- file.path(hub_root, "retrospective-data/2025-2026/rounds", paste0(reference, ".csv"))
  if (file.exists(retrospective)) {
    rows <- read_hub_table(retrospective, cutoff)
    inputs <- retrospective
  } else {
    if (reference <= as.Date("2026-05-17")) stop("A fixed historical round file is required")
    history <- file.path(project_root, "data/history/history-through-2026-05-10.csv")
    live <- file.path(hub_root, "target-data/time-series.csv")
    rows <- read_hub_table(history, cutoff)
    fresh <- read_hub_table(live, cutoff)
    # Live data supersede the history even when a new value is suppressed.
    key <- function(x) paste(x$location, x$target_end_date)
    rows <- rbind(rows[!key(rows) %in% key(fresh), , drop = FALSE], fresh)
    inputs <- c(history, live)
  }
  values <- setNames(lapply(LOCATIONS, function(loc) {
    keep <- rows$location == loc & rows$status == "available"
    setNames(as.numeric(rows$value[keep]), as.character(rows$target_end_date[keep]))
  }), LOCATIONS)
  if (any(!vapply(values, function(x) as.character(cutoff) %in% names(x), logical(1)))) {
    stop("Missing current counts; refusing stale data")
  }
  list(values = values, rows = rows, inputs = inputs, cutoff = cutoff, reference = reference)
}

easter_sunday <- function(year) {
  a <- year %% 19; b <- year %/% 100; c <- year %% 100
  d <- b %/% 4; e <- b %% 4; f <- (b + 8) %/% 25; g <- (b - f + 1) %/% 3
  h <- (19 * a + b - d - g + 15) %% 30
  i <- c %/% 4; k <- c %% 4; l <- (32 + 2 * e + 2 * i - h - k) %% 7
  m <- (a + 11 * h + 22 * l) %/% 451
  month <- (h + l - 7 * m + 114) %/% 31
  day <- (h + l - 7 * m + 114) %% 31 + 1
  as.Date(sprintf("%04d-%02d-%02d", year, month, day))
}

calendar_week_r <- function(end) {
  dates <- as.Date(end) - 0:6
  month <- as.integer(format(dates, "%m")); day <- as.integer(format(dates, "%d"))
  easter <- as.Date(vapply(as.integer(format(dates, "%Y")), function(y) as.character(easter_sunday(y)), character(1)))
  difference <- as.numeric(dates - easter)
  c(winter = mean((month == 12 & day >= 24) | (month == 1 & day <= 6)),
    christmas = as.numeric(any(month == 12 & day == 25)),
    new_year = as.numeric(any(month == 1 & day == 1)),
    easter = mean(difference >= -2 & difference <= 1))
}

base_features_r <- function(series, origin, steps) {
  lags <- c(0, 1, 2, 4)
  count <- unname(series[as.character(as.Date(origin) - 7 * lags)])
  if (anyNA(count)) return(NULL)
  logs <- log1p(count)
  phase <- 2 * pi * as.numeric(as.Date(origin) + 7 * steps - as.Date("2000-01-01")) / 365.2425
  c(level = logs[1], g1 = logs[1] - logs[2], g2 = (logs[1] - logs[3]) / 2,
    g4 = (logs[1] - logs[4]) / 4,
    sin1 = sin(phase), cos1 = cos(phase), sin2 = sin(2 * phase), cos2 = cos(2 * phase))
}

features_r <- function(values, location, origin, steps) {
  base <- base_features_r(values[[location]], origin, steps)
  if (is.null(base)) return(NULL)
  interactions <- c(g2_level = base[["g2"]] * base[["level"]],
                    g4_level = base[["g4"]] * base[["level"]],
                    g2_sin1 = base[["g2"]] * base[["sin1"]], g2_cos1 = base[["g2"]] * base[["cos1"]])
  national <- numeric(0)
  if (location != "SE") {
    nb <- base_features_r(values$SE, origin, steps)
    if (is.null(nb)) return(NULL)
    national <- c(national_g1 = nb[["g1"]], national_g4 = nb[["g4"]],
                  relative_g2 = base[["g2"]] - nb[["g2"]], log_count_contrast = base[["level"]] - nb[["level"]])
  }
  observed_calendar <- calendar_week_r(origin)
  target_calendar <- calendar_week_r(as.Date(origin) + 7 * steps)
  names(observed_calendar) <- paste0("observed_", names(observed_calendar))
  names(target_calendar) <- paste0("target_", names(target_calendar))
  # A one-week target New Year indicator equals the observed Christmas indicator.
  if (steps == 1L) target_calendar <- target_calendar[names(target_calendar) != "target_new_year"]
  list(x = c(base, interactions, national, observed_calendar, target_calendar), offset = unname(base[["level"]]))
}

prepare_stan_data <- function(round, location, horizon) {
  if (!location %in% LOCATIONS || !horizon %in% 0:3) stop("Unknown location/horizon")
  values <- lapply(round$values, function(x) x[as.Date(names(x)) <= round$cutoff])
  query <- features_r(values, location, round$cutoff, horizon + 1L)
  x <- list(); y <- numeric(0); offsets <- numeric(0); targets <- numeric(0)
  origins <- sort(as.Date(names(values[[location]])))
  for (i in seq_along(origins)) {
    origin <- origins[i]; target <- origin + 7 * (horizon + 1L)
    if (target > round$cutoff || !as.character(target) %in% names(values[[location]])) next
    lags <- c(0, 1, 2, 4)
    used <- c(origin - 7 * lags, target)
    affected <- any(used >= as.Date("2020-03-09") & used <= as.Date("2022-06-30"))
    if (affected) next
    feature <- features_r(values, location, origin, horizon + 1L)
    if (is.null(feature)) next
    x[[length(x) + 1L]] <- feature$x
    y <- c(y, unname(values[[location]][as.character(target)]))
    offsets <- c(offsets, feature$offset); targets <- c(targets, as.numeric(target))
  }
  if (length(y) < 104 || is.null(query)) {
    return(list(fallback = TRUE, value = unname(values[[location]][as.character(round$cutoff)]), n = length(y)))
  }
  raw <- do.call(rbind, x)
  weights <- rep(1, length(y))
  center <- colSums(raw * weights) / sum(weights)
  scale <- pmax(sqrt(colSums(sweep(raw, 2, center)^2 * weights) / sum(weights)), 0.05)
  normalized <- sweep(sweep(raw, 2, center), 2, scale, "/")
  if (qr(cbind(1, normalized), tol = 1e-10)$rank < ncol(raw) + 1L) stop("Training design is rank deficient")
  list(fallback = FALSE,
       stan_data = c(list(N = nrow(raw), P = ncol(raw), X = unname(normalized),
                         y = as.integer(y), log_offset = offsets,
                         x_forecast = unname((query$x - center) / scale), offset_forecast = query$offset), DEFAULT_PRIORS),
       feature_names = colnames(raw), center = center, scale = scale, targets = as.Date(targets, origin = "1970-01-01"),
       raw = raw, raw_query = query$x)
}

sampling_diagnostics <- function(fit, max_treedepth = 12L) {
  summary <- fit$summary(variables = c("intercept", "beta", "log_alpha", "mu_forecast"))
  sampler <- fit$sampler_diagnostics(format = "draws_array")
  divergences <- sum(sampler[, , "divergent__"])
  depth <- sum(sampler[, , "treedepth__"] >= max_treedepth)
  ebfmi <- vapply(seq_len(dim(sampler)[2]), function(chain) {
    energy <- sampler[, chain, "energy__"]
    mean(diff(energy)^2) / stats::var(energy)
  }, numeric(1))
  max_rhat <- max(summary$rhat)
  min_bulk <- min(summary$ess_bulk); min_tail <- min(summary$ess_tail)
  finite <- all(is.finite(c(max_rhat, min_bulk, min_tail, ebfmi)))
  pass <- finite && divergences == 0 && depth == 0 && max_rhat <= 1.01 &&
    min_bulk >= 400 && min_tail >= 400 && min(ebfmi) >= 0.3
  list(pass = pass, divergences = divergences, max_treedepth_hits = depth,
       max_rhat = max_rhat, min_ess_bulk = min_bulk, min_ess_tail = min_tail,
       min_ebfmi = min(ebfmi), parameter_summary = summary)
}

prior_predictive_check <- function(prepared, seed, draws = 2000) {
  set.seed(seed)
  d <- prepared$stan_data
  beta <- matrix(rnorm(draws * d$P, 0, d$beta_sd), nrow = draws)
  eta <- d$offset_forecast + rnorm(draws, 0, d$intercept_sd) + as.numeric(beta %*% d$x_forecast)
  alpha <- exp(rnorm(draws, d$log_alpha_mean, d$log_alpha_sd))
  mu <- exp(eta)
  replicated <- rnbinom(draws, mu = mu, size = 1 / alpha)
  list(draws = draws, mu_quantiles = quantile(mu, c(.025, .5, .975)),
       count_quantiles = quantile(replicated, c(.025, .5, .975)),
       count_fraction_above_100000 = mean(replicated > 100000))
}
