# Pinned direct dependencies for the Bayesian R/Stan implementation.
cran <- "https://cloud.r-project.org"
installed_version <- function(package) tryCatch(as.character(utils::packageVersion(package)), error = function(e) "")
if (!nzchar(installed_version("remotes"))) utils::install.packages("remotes", repos = cran)
for (package in c("jsonlite", "posterior", "yaml", "digest")) {
  wanted <- c(jsonlite = "2.0.0", posterior = "1.7.0", yaml = "2.3.12", digest = "0.6.39")[[package]]
  if (installed_version(package) != wanted) {
    remotes::install_version(package, version = wanted, repos = cran, upgrade = "never")
  }
}
if (installed_version("cmdstanr") != "0.9.0") {
  remotes::install_github("stan-dev/cmdstanr@da99e2ba954658bdad63bffb738c4444c33a4e0e", upgrade = "never")
}
version <- tryCatch(as.character(cmdstanr::cmdstan_version()), error = function(e) "")
if (!identical(version, "2.37.0")) cmdstanr::install_cmdstan(version = "2.37.0", cores = 2, quiet = TRUE)
cat("CmdStanR", as.character(packageVersion("cmdstanr")), "and CmdStan", as.character(cmdstanr::cmdstan_version()), "are ready.\n")
