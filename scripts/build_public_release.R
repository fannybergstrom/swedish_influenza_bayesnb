#!/usr/bin/env Rscript
entry<-grep('^--file=',commandArgs(FALSE),value=TRUE)
project_root<-normalizePath(file.path(dirname(sub('^--file=','',entry)),'..'))
source(file.path(project_root,'R/project.R'))
default_source<-if(dir.exists(file.path(project_root,'release/bergstrom-bayesNB')))file.path(project_root,'release/bergstrom-bayesNB')else project_root
p<-parse_options(commandArgs(TRUE),list(source_root=default_source,output_root=file.path(project_root,'release')))$options
source_root<-normalizePath(p$source_root);public<-file.path(p$output_root,'bergstrom-bayesNB');hub<-file.path(p$output_root,'hub-submission')
if(dir.exists(public)||dir.exists(hub))stop('Choose a new --output-root; package folders already exist')
meta<-list.files(file.path(source_root,'model-metadata'))
if(!identical(meta,'bergstrom-bayesNB.yml')||dir.exists(file.path(source_root,'provenance')))stop('Source must be the single-model publication tree')
roots<-c('R','scripts','tests','stan','automation','.github','docs','data','reports','validation','model-metadata','model-output')
paths<-unlist(lapply(roots,function(d)list.files(file.path(source_root,d),recursive=TRUE,all.files=TRUE,full.names=TRUE)))
paths<-c(paths,file.path(source_root,c('README.md','LICENSE','CITATION.cff','.gitignore')))
paths<-paths[file.exists(paths)&!dir.exists(paths)];relative<-substring(paths,nchar(source_root)+2L)
keep<-relative!='stan/seasonal_nb'&!grepl('(^|/)(tmp|output|\\.git|__pycache__)(/|$)|\\.(rds|zip|py|pyc|docx|aux|log|out|fls|fdb_latexmk|o|hpp|exe)$|/draws[^/]*\\.csv$|(^|/)\\.DS_Store$',relative,ignore.case=TRUE)
paths<-paths[keep];relative<-relative[keep]
dir.create(public,recursive=TRUE);dir.create(hub,recursive=TRUE)
for(i in seq_along(paths)){dest<-file.path(public,relative[i]);dir.create(dirname(dest),recursive=TRUE,showWarnings=FALSE);stopifnot(file.copy(paths[i],dest))}
portable<-function(x){if(is.character(x))return(gsub(paste0(source_root,'/'),'',x,fixed=TRUE));if(is.list(x)){out<-lapply(x,portable);if(!is.null(names(x)))names(out)<-portable(names(x));return(out)};x}
for(path in list.files(public,pattern='\\.json$',recursive=TRUE,full.names=TRUE)){raw<-paste(readLines(path,warn=FALSE),collapse='\n');if(grepl(paste0(source_root,'/'),raw,fixed=TRUE))write_json_r(portable(read_json_r(path)),path)}
hub_paths<-c('model-metadata/bergstrom-bayesNB.yml',file.path('model-output/bergstrom-bayesNB',list.files(file.path(public,'model-output/bergstrom-bayesNB'),pattern='\\.csv$')))
for(path in hub_paths){dest<-file.path(hub,path);dir.create(dirname(dest),recursive=TRUE,showWarnings=FALSE);stopifnot(file.copy(file.path(public,path),dest))}
files<-list.files(public,all.files=TRUE,recursive=TRUE,full.names=TRUE);files<-files[!dir.exists(files)]
write.csv(data.frame(path=substring(files,nchar(public)+2L),bytes=file.info(files)$size,sha256=vapply(files,sha256_file,character(1)),row.names=NULL),file.path(public,'PUBLICATION_MANIFEST.csv'),row.names=FALSE)
cat('Prepared',public,'and',hub,'\n')
