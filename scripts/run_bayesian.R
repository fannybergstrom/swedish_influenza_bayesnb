#!/usr/bin/env Rscript
entry<-grep('^--file=',commandArgs(FALSE),value=TRUE)
project_root<-normalizePath(file.path(dirname(sub('^--file=','',entry)),'..'))
for(n in c('bayesian_model','bayesian_fitting','project','submission'))source(file.path(project_root,'R',paste0(n,'.R')))
options<-parse_options(commandArgs(TRUE),list(reference_date=as.character(next_reference_date()),hub_root=file.path(project_root,'data/hub-live'),
 output_root=file.path(project_root,'reports/forecasts'),submission_root=file.path(project_root,'model-output'),metadata_root=file.path(project_root,'model-metadata'),
 locations=paste(LOCATIONS,collapse=','),horizons='0,1,2,3',chains='4',parallel_chains='4',warmup='1000',samples='1000',seed='20261111'))$options
for(n in c('chains','parallel_chains','warmup','samples','seed')){options[[n]]<-as.integer(options[[n]]);if(is.na(options[[n]])||options[[n]]<1)stop('Invalid sampler setting')}
if(options$chains<4)stop('At least four chains required')
locations<-strsplit(options$locations,',',fixed=TRUE)[[1]];horizons<-as.integer(strsplit(options$horizons,',',fixed=TRUE)[[1]])
if(any(!locations%in%LOCATIONS)||any(!horizons%in%0:3)||anyDuplicated(locations)||anyDuplicated(horizons))stop('Invalid tasks')
reference<-as.Date(options$reference_date);round<-load_round_r(options$hub_root,reference,project_root)
run_root<-file.path(options$output_root,as.character(reference));dir.create(run_root,recursive=TRUE,showWarnings=FALSE)
plan<-list(model_id=BAYES_MODEL_ID,version=BAYES_MODEL_VERSION,reference_date=as.character(reference),cutoff=as.character(round$cutoff),
 priors=DEFAULT_PRIORS,sampler=options[c('chains','warmup','samples','seed')],input_md5=as.list(tools::md5sum(round$inputs)),
 source_md5=as.list(tools::md5sum(file.path(project_root,c('R/bayesian_model.R','R/bayesian_fitting.R','stan/seasonal_nb.stan','scripts/run_bayesian.R')))),status='running')
write_json_r(plan,file.path(run_root,'run-specification.json'))
model<-cmdstanr::cmdstan_model(file.path(project_root,'stan/seasonal_nb.stan'),cpp_options=list(PRECOMPILED_HEADERS=FALSE),quiet=TRUE)
forecasts<-intervals<-diagnostics<-dispersion<-list()
for(loc in locations)for(h in horizons) {
 task<-paste0(loc,'-h',h);cat('Fitting',task,'\n');flush.console()
 d<-prepare_stan_data(round,loc,h)
 result<-fit_bayesian_task(d,model,file.path(run_root,task),options$seed+match(loc,LOCATIONS)*10L+h,options$chains,options$parallel_chains,options$warmup,options$samples)
 forecasts[[task]]<-data.frame(reference_date=as.character(reference),target='weekly incident influenza cases',horizon=h,location=loc,output_type='mean',output_type_id='',value=round(result$value,6))
 if(!is.null(result$intervals))intervals[[task]]<-cbind(location=loc,horizon=h,result$intervals)
 diagnostics[[task]]<-c(list(location=loc,horizon=h),result$diagnostic)
 if(!is.null(result$alpha))dispersion[[task]]<-data.frame(location=loc,horizon=h,lower=result$alpha[1],median=result$alpha[2],upper=result$alpha[3])
 cat(task,result$diagnostic$status,'\n');flush.console()
}
rows<-do.call(rbind,forecasts);complete<-setequal(locations,LOCATIONS)&&setequal(horizons,0:3)
if(any(!is.finite(rows$value)|rows$value<0))stop('Invalid forecast')
output<-write_forecast_r(rows,reference,BAYES_MODEL_ID,file.path(run_root,if(complete)'model-output'else'partial-output'))
if(complete){plan$validation<-validate_forecast_r(output,options$metadata_root,file.path(options$hub_root,'hub-config/model-metadata-schema.json'));plan$submission_file<-write_forecast_r(rows,reference,BAYES_MODEL_ID,options$submission_root)}
if(length(intervals))write.csv(do.call(rbind,intervals),file.path(run_root,'intervals.csv'),row.names=FALSE)
if(length(dispersion))write.csv(do.call(rbind,dispersion),file.path(run_root,'dispersion.csv'),row.names=FALSE)
write_json_r(diagnostics,file.path(run_root,'diagnostics.json'))
cols<-unique(unlist(lapply(diagnostics,names)))
write.csv(do.call(rbind,lapply(diagnostics,function(x){for(n in setdiff(cols,names(x)))x[[n]]<-NA;as.data.frame(x[cols])})),file.path(run_root,'diagnostics.csv'),row.names=FALSE)
plan$status<-'completed locally';plan$forecast_file<-output;plan$complete_round<-complete
plan$runtime<-list(R=R.version.string,cmdstanr=as.character(packageVersion('cmdstanr')),cmdstan=as.character(cmdstanr::cmdstan_version()))
write_json_r(plan,file.path(run_root,'run-specification.json'));cat('Saved',output,'\n')
