#!/usr/bin/env Rscript
source('R/project.R');source('R/bayesian_model.R');source('R/bayesian_fitting.R');source('R/evaluation.R')
root<-'reports/evaluation';raw<-read_scores_r(file.path(root,'forecasts.csv'))
truth_path<-'data/hub-snapshot/retrospective-data/2025-2026/final-outcomes.csv';truth<-read_scores_r(truth_path);truth<-truth[truth$status=='available',]
records<-matched_records_r(raw,truth)
refs<-read_scores_r('data/hub-snapshot/retrospective-data/2025-2026/manifest.csv')$reference_date
check_grid_r(records,refs);metrics<-metric_rows_r(records)
write_scores_r(records,file.path(root,'matched-scores.csv'));write_scores_r(metrics,file.path(root,'metrics.csv'))
acf<-list()
for(loc in LOCATIONS)for(h in 0:3){z<-records[records$location==loc&records$horizon==h,];acf[[length(acf)+1L]]<-cbind(location=loc,horizon=h,weekly_correlations(as.Date(z$target_end_date),z$error))}
write_scores_r(do.call(rbind,acf),file.path(root,'forecast-error-correlations.csv'))
checks<-read_scores_r(file.path(root,'sampling-diagnostics.csv'));stopifnot(nrow(checks)==396,all(checks$pass))
overall<-metrics[metrics$location=='all'&metrics$horizon=='all',]
write_json_r(list(model_id=BAYES_MODEL_ID,version=BAYES_MODEL_VERSION,tasks=nrow(records),overall=overall,
 sampling=list(tasks=nrow(checks),max_rhat=max(checks$max_rhat),min_bulk_ess=min(checks$min_ess_bulk),min_tail_ess=min(checks$min_ess_tail),divergences=sum(checks$divergences)),
 inputs=list(forecasts=sha256_file(file.path(root,'forecasts.csv')),outcomes=sha256_file(truth_path)),
 scoring_source_sha256=sha256_file('scripts/score_bayesian.R'),scoring_helpers_sha256=sha256_file('R/evaluation.R'),
 interpretation='Retrospective 2025/26 evaluation; outcomes informed model development.'),file.path(root,'summary.json'))
writeLines(c('# Model evaluation','',
 'The current model is evaluated on 396 forecasts from 33 reference rounds, three locations and four horizons. The 2025/26 outcomes informed model development; these are retrospective results.','',
 '| RMSE | MAE | WIS | 95% predictive coverage |','|---:|---:|---:|---:|',
 sprintf('| %.2f | %.2f | %.2f | %.1f%% |',overall$rmse,overall$mae,overall$wis,100*overall$covered95),'',
 'The forecast table includes posterior means, count quantiles, conditional-mean quantiles, dispersion summaries and numerical diagnostics. Stratified metrics are in `metrics.csv`.',
 'Training residual and forecast-error correlations are recorded by location and lead time.','',
 '```sh','Rscript scripts/score_bayesian.R','```'),file.path(root,'README.md'))
print(overall[,c('rmse','mae','wis','covered95')],row.names=FALSE)
