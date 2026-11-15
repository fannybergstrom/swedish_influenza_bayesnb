#!/usr/bin/env Rscript
entry<-grep('^--file=',commandArgs(FALSE),value=TRUE)
project_root<-normalizePath(file.path(dirname(sub('^--file=','',entry)),'..'))
source(file.path(project_root,'R/project.R'));source(file.path(project_root,'R/bayesian_model.R'))
p<-parse_options(commandArgs(TRUE),list(ref='main',output_root=file.path(project_root,'data/hub-live')))$options
repo<-'philipgerlee/swedish_forecasting_hub'
tmp<-tempfile('hub-release-');dir.create(tmp)
fetch<-function(url,dest){utils::download.file(url,dest,mode='wb',quiet=TRUE,method='libcurl');if(!file.exists(dest)||file.info(dest)$size==0)stop('Empty download')}
if(grepl('^[0-9a-f]{40}$',p$ref))sha<-p$ref else {
 fetch(paste0('https://api.github.com/repos/',repo,'/commits/',URLencode(p$ref,reserved=TRUE)),file.path(tmp,'commit.json'))
 sha<-read_json_r(file.path(tmp,'commit.json'))$sha
}
stopifnot(grepl('^[0-9a-f]{40}$',sha))
paths<-c('target-data/time-series.csv','hub-config/admin.json','hub-config/model-metadata-schema.json','submission-tools/validate_submission.R')
for(path in paths){dest<-file.path(tmp,path);dir.create(dirname(dest),recursive=TRUE,showWarnings=FALSE);fetch(paste0('https://raw.githubusercontent.com/',repo,'/',sha,'/',path),dest)}
rows<-read_hub_table(file.path(tmp,paths[1]),as.Date('9999-12-31'))
stopifnot(nrow(rows)>0,all(LOCATIONS%in%rows$location))
for(path in paths[2:3])read_json_r(file.path(tmp,path))
invisible(parse(file.path(tmp,paths[4]),keep.source=FALSE))
provenance<-list(repository=repo,commit=sha,retrieved_at=format(Sys.time(),'%Y-%m-%dT%H:%M:%SZ',tz='UTC'),
 latest_observation=as.character(max(rows$target_end_date)),files=lapply(paths,function(path)list(path=path,url=paste0('https://raw.githubusercontent.com/',repo,'/',sha,'/',path),sha256=sha256_file(file.path(tmp,path)))))
# Only data, schemas and the official R helper are copied into the project.
for(path in paths[1:3]){dest<-file.path(p$output_root,path);dir.create(dirname(dest),recursive=TRUE,showWarnings=FALSE);if(!file.copy(file.path(tmp,path),dest,overwrite=TRUE))stop('Cannot copy download')}
stopifnot(file.copy(file.path(tmp,paths[4]),file.path(project_root,'validation/hub/validate_submission.R'),overwrite=TRUE))
write_json_r(provenance,file.path(p$output_root,'provenance.json'));unlink(tmp,recursive=TRUE)
cat('Refreshed release',sha,'through',provenance$latest_observation,'\n')
