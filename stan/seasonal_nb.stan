// One location and one direct forecast horizon per fit.
data {
  int<lower=1> N;
  int<lower=1> P;
  matrix[N, P] X;
  array[N] int<lower=0> y;
  vector[N] log_offset;
  vector[P] x_forecast;
  real offset_forecast;
  real<lower=0> intercept_sd;
  real<lower=0> beta_sd;
  real log_alpha_mean;
  real<lower=0> log_alpha_sd;
}
parameters {
  real intercept;
  vector[P] beta;
  real log_alpha;
}
model {
  real phi = exp(-log_alpha);
  intercept ~ normal(0, intercept_sd);
  beta ~ normal(0, beta_sd);
  log_alpha ~ normal(log_alpha_mean, log_alpha_sd);
  target += neg_binomial_2_log_glm_lpmf(y | X, log_offset + intercept, beta, phi);
}
generated quantities {
  real<lower=0> alpha = exp(log_alpha);
  real log_mu_forecast = offset_forecast + intercept + dot_product(x_forecast, beta);
  real<lower=0> mu_forecast = exp(log_mu_forecast);
  int y_forecast = neg_binomial_2_log_rng(log_mu_forecast, exp(-log_alpha));
  real y_rep_mean;
  real y_rep_zero_fraction;
  int y_rep_max = 0;
  {
    vector[N] eta = log_offset + intercept + X * beta;
    real total = 0;
    int zeros = 0;
    for (n in 1:N) {
      int replicated = neg_binomial_2_log_rng(eta[n], exp(-log_alpha));
      total += replicated;
      zeros += replicated == 0;
      y_rep_max = max(y_rep_max, replicated);
    }
    y_rep_mean = total / N;
    y_rep_zero_fraction = zeros * 1.0 / N;
  }
}
