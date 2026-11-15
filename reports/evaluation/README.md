# Model evaluation

The current model is evaluated on 396 forecasts from 33 reference rounds, three locations and four horizons. The 2025/26 outcomes informed model development; these are retrospective results.

| RMSE | MAE | WIS | 95% predictive coverage |
|---:|---:|---:|---:|
| 254.53 | 102.79 | 51.36 | 95.2% |

The forecast table includes posterior means, count quantiles, conditional-mean quantiles, dispersion summaries and numerical diagnostics. Stratified metrics are in `metrics.csv`.
Training residual and forecast-error correlations are recorded by location and lead time.

```sh
Rscript scripts/score_bayesian.R
```
