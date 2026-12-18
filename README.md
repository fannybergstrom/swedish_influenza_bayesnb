# Bayesian seasonal negative-binomial influenza forecasts

`bergstrom-bayesNB` (version 1.0.0) is a Bayesian seasonal negative-binomial
model developed for contribution to the
[Swedish Forecasting Hub](https://github.com/philipgerlee/swedish_forecasting_hub).
It forecasts weekly reported influenza counts for Sweden, Skåne and Västra
Götaland at four lead times and is implemented in R and Stan through CmdStanR.

The hub is a research pilot for comparing weekly influenza forecasts.
Forecasts are prepared using its surveillance data and forecast targets,
with model metadata and CSV outputs following the
[hub's submission guidelines](https://github.com/philipgerlee/swedish_forecasting_hub/blob/main/docs/model-submissions.md).

The [methods PDF](docs/negative_binomial_methods.pdf) and
[LaTeX source](docs/negative_binomial_methods.tex) describe the specification.

## Latest forecast

The [20 December 2026 forecast](model-output/bergstrom-bayesNB/2026-12-20-bergstrom-bayesNB.csv)
uses observations through 13 December, released on 18 December 2026 at
09:31:19 UTC: Sweden 1,636 cases, Skåne 224 and Västra Götaland 213.
It covers the weeks ending 20 and 27 December 2026 and 3 and 10 January 2027.
All twelve fits passed the sampling gate, and the forecast passed the project
and published hub checks, including data freshness and the submission deadline.
Sampling diagnostics and uncertainty summaries are in
[`reports/forecasts/2026-12-20/`](reports/forecasts/2026-12-20/).

## Model

Each location and lead time has its own NB2 regression, with variance
`mu + alpha*mu^2`. The log mean combines a `log(1+current count)` offset with
standardised recent level and growth, annual harmonics, growth interactions,
national information for regional forecasts, and Christmas/New Year/Easter
calendar predictors. Required count lags are 0, 1, 2 and 4. Every design must
have full column rank.

Intercept and slope prior standard deviations are 1 and `1/sqrt(10)`.
`log(alpha)` has a normal prior with mean `log(0.1)` and standard deviation 1.5.
Training examples touching 9 March 2020–30 June 2022 are excluded. Remaining
rows have equal likelihood weight; standardisation is fitted on those rows.
Counts marked unavailable or suppressed are missing observations.

Four NUTS chains use 1,000 warmup and 1,000 retained iterations each. Forecasts
average the conditional mean over posterior draws. Predictive count intervals
and credible intervals for the mean are saved separately. With fewer than
104 eligible examples or incomplete forecast predictors, the model uses a
labelled persistence fallback. Missing current counts stop the round.

## Run

The pinned environment is R 4.5.2, CmdStanR 0.9.0, CmdStan 2.37.0,
posterior 1.7.0, jsonlite 2.0.0, yaml 2.3.12 and digest 0.6.39.

```sh
Rscript R/install_dependencies.R
Rscript scripts/refresh_hub_data.R
Rscript automation/select_round.R
Rscript scripts/run_bayesian.R --reference-date 2026-12-20
Rscript scripts/validate_submission.R model-output/bergstrom-bayesNB/2026-12-20-bergstrom-bayesNB.csv --source-data data/hub-live/target-data/time-series.csv --check-deadline
```

Without `--reference-date`, the upcoming Sunday is selected using Stockholm
time. The downloader pins a public hub commit and records file hashes.
For a fixed data release, use `--ref COMMIT_SHA`.

| Forecast option | Default |
|---|---|
| `--hub-root PATH` | `data/hub-live` |
| `--output-root PATH` | `reports/forecasts` |
| `--submission-root PATH` | `model-output` |
| `--locations SE,SE-M,SE-O` | All three locations |
| `--horizons 0,1,2,3` | All four horizons |
| `--chains`, `--parallel-chains` | 4, 4 |
| `--warmup`, `--samples` | 1000, 1000 |
| `--seed INTEGER` | 20261111 |

Restricted task sets are saved as partial diagnostic runs. Complete files
are written under `model-output/bergstrom-bayesNB/`. Diagnostics and intervals
are under `reports/forecasts/REFERENCE_DATE/`.

Historical runs use their corresponding fixed round CSV. Live runs combine
`data/history/history-through-2026-05-10.csv` with the hub's current target
file. Live rows take precedence on matching location/date keys, including
suppressed counts. Weeks remain on the actual calendar grid.

## Computation and output

Stan evaluates the likelihood with `neg_binomial_2_log_glm_lpmf`, using the
non-intercept matrix, offsets plus the intercept, slopes and `phi=1/alpha`.
NUTS uses a dense Euclidean metric, target acceptance 0.95, maximum tree depth
12 and initial step size 0.01. Task seeds are
`base_seed + 10*location_index + horizon`, with indices 1, 2 and 3 for Sweden,
Skåne and Västra Götaland. A failed sampling gate permits one longer retry.

Every fit requires Rhat ≤1.01, bulk/tail ESS ≥400, zero divergences and
maximum-depth hits, and minimum chain E-BFMI ≥0.3. Parameter summaries,
prior/posterior predictive checks and weekly-grid residual correlations are
retained. Chain CSVs use 12 significant figures.

Predictive count quantiles use R `type=1`; conditional-mean and dispersion
quantiles use `type=7`. Forecast probabilities are 0.025, 0.1, 0.25, 0.5, 0.75,
0.9 and 0.975. Dispersion summaries use 0.025, 0.5 and 0.975.

The complete hub CSV has twelve rows and these columns:

```text
reference_date,target,horizon,location,output_type,output_type_id,value
```

The target is `weekly incident influenza cases`; horizons are 0–3,
`output_type` is `mean`, and `output_type_id` is empty. Values use six decimal
places. Separate `intervals.csv` and `dispersion.csv` contain uncertainty
summaries. The validator checks metadata, complete tasks, freshness, release
times and the Stockholm deadline, and calls the published hub R helper.

## Evaluation

The [evaluation report](reports/evaluation/README.md) covers 396 current-model
forecasts from 33 fixed 2025/26 rounds. RMSE is 254.53, MAE 102.79, WIS 51.36,
and 95% predictive coverage 95.2%. The evaluated season informed model
development, so these are retrospective results.

Recompute scores from the included forecasts:

```sh
Rscript scripts/score_bayesian.R
```

To refit all 396 tasks and then score them:

```sh
Rscript scripts/evaluate_bayesian.R
Rscript scripts/score_bayesian.R
```

The retrospective sampler uses four chains with 500 warmup and 1,000 retained
iterations and the same diagnostic gate. Outcomes are read by scoring after
forecasts are generated.

Run the checks:

```sh
Rscript tests/test_bayesian.R
Rscript tests/test_evaluation.R
Rscript tests/test_submission.R
Rscript scripts/validate_submission.R model-output/bergstrom-bayesNB/*.csv
```

The included 33 historical forecast files are retrospective outputs from this
model. The 15 November 2026 file uses observations through 8 November 2026.
The 22 November 2026 file uses observations through 15 November 2026.
The 29 November 2026 file uses observations through 22 November 2026.
The 6 December 2026 file uses observations through 29 November 2026.
The 13 December 2026 file uses observations through 6 December 2026.
The 20 December 2026 file uses observations through 13 December 2026.

## Documentation and repository

```sh
Rscript scripts/compile_documentation.R
```

Local compilation requires `latexmk` and saves the PDF beside its TeX source.
The weekly preparation workflow uses manual dispatch. The deterministic
check workflow runs on pushes and pull requests. The hub-operator workflow
in `automation/` requires a configured model repository and registered
metadata before activation.

Public inputs and their source hashes are recorded under `data/`. The
retrospective snapshot is commit `24886e666c0e594a2b83c96823c809b0c48c8fe9`;
the included live release is `4ded7749d5bf8c473d0742dd5fca75a5ee5db425`.
Code is GPL-3.0 and model forecasts are CC BY 4.0. Posterior draws, fit caches
and compiled binaries are excluded from the publication package.
