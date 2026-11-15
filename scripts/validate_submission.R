#!/usr/bin/env Rscript
entry<-grep('^--file=',commandArgs(FALSE),value=TRUE)
project_root<-normalizePath(file.path(dirname(sub('^--file=','',entry)),'..'))
source(file.path(project_root,'R/project.R'));source(file.path(project_root,'R/bayesian_model.R'));source(file.path(project_root,'R/submission.R'))
p<-parse_options(commandArgs(TRUE),list(metadata_root=file.path(project_root,'model-metadata'),schema=file.path(project_root,'data/hub-live/hub-config/model-metadata-schema.json'),
 json_output='',check_deadline=FALSE,source_data=''),flags='check_deadline')
if(!length(p$files))stop('Provide forecast CSV paths')
results<-lapply(p$files,function(path){
 result<-validate_forecast_r(path,p$options$metadata_root,p$options$schema,check_deadline=p$options$check_deadline,
  source_data=if(nzchar(p$options$source_data))p$options$source_data else NULL)
 status<-system2(file.path(R.home('bin'),'Rscript'),c(shQuote(file.path(project_root,'validation/hub/validate_submission.R')),shQuote(path)),stdout=TRUE,stderr=TRUE)
 if(!is.null(attr(status,'status'))&&attr(status,'status')!=0)stop(paste(status,collapse='\n'))
 cat(result$status,basename(path),'\n');result
})
if(nzchar(p$options$json_output))write_json_r(results,p$options$json_output)
