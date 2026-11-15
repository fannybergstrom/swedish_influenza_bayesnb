#!/usr/bin/env Rscript
# Fit retrospective forecasts before running the outcome-scoring command.
source('R/bayesian_model.R');source('R/bayesian_fitting.R');source('R/project.R');source('R/submission.R')
root<-'reports/evaluation';refs<-read.csv('data/hub-snapshot/retrospective-data/2025-2026/manifest.csv',colClasses='character')$reference_date
model<-cmdstanr::cmdstan_model('stan/seasonal_nb.stan',cpp_options=list(PRECOMPILED_HEADERS=FALSE),quiet=TRUE)
rows<-diagnostics<-list()
for(ref in refs) {
 round<-load_round_r('data/hub-snapshot',ref)
 for(loc in LOCATIONS)for(h in 0:3) {
  task<-paste0(loc,'-h',h);directory<-file.path(root,'fits',ref,task)
  prepared<-prepare_stan_data(round,loc,h);if(prepared$fallback)stop('Fitted tasks required for this evaluation')
  cat(ref,task,'\n');flush.console()
  result<-fit_bayesian_task(prepared,model,directory,20261111L+match(loc,LOCATIONS)*10L+h+match(ref,refs)*100L,warmup=500L,samples=1000L,retain_draws=FALSE)
  row<-data.frame(reference_date=ref,location=loc,horizon=h,mean=result$value,alpha_lower=result$alpha[1],alpha_median=result$alpha[2],alpha_upper=result$alpha[3],
   max_rhat=result$diagnostic$max_rhat,min_ess_bulk=result$diagnostic$min_ess_bulk,min_ess_tail=result$diagnostic$min_ess_tail,divergences=result$diagnostic$divergences,attempt=result$diagnostic$attempt)
  for(i in seq_len(nrow(result$intervals))){q<-sprintf('%03d',as.integer(round(result$intervals$probability[i]*1000)));row[[paste0('pred_q',q)]]<-result$intervals$predictive_count_quantile[i];row[[paste0('mu_q',q)]]<-result$intervals$mean_credible_quantile[i]}
  rows[[length(rows)+1L]]<-row
  diagnostics[[length(diagnostics)+1L]]<-as.data.frame(c(list(reference_date=ref,location=loc,horizon=h),result$diagnostic))
 }
 z<-do.call(rbind,rows);z<-z[z$reference_date==ref,]
 write_forecast_r(data.frame(reference_date=ref,target='weekly incident influenza cases',horizon=z$horizon,location=z$location,output_type='mean',output_type_id='',value=z$mean),ref,BAYES_MODEL_ID,'model-output')
}
write.csv(do.call(rbind,rows),file.path(root,'forecasts.csv'),row.names=FALSE)
write.csv(do.call(rbind,diagnostics),file.path(root,'sampling-diagnostics.csv'),row.names=FALSE)
