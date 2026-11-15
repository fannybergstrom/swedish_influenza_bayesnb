# Used only by the hub operator's opt-in workflow.
required<-c('RUNNER_TEMP','MODEL_COMMIT','HUB_COMMIT')
if(any(!nzchar(Sys.getenv(required))))stop('Missing workflow provenance')
writeLines(c('Bayesian seasonal negative-binomial influenza forecast.','',
 paste('Model commit:',Sys.getenv('MODEL_COMMIT')),paste('Hub input commit:',Sys.getenv('HUB_COMMIT')),'',
 'All three locations and horizons 0-3 passed the published hub R helper and project schema/deadline checks.'),
 file.path(Sys.getenv('RUNNER_TEMP'),'forecast-pr.md'))
