#!/usr/bin/env Rscript
entry<-grep('^--file=',commandArgs(FALSE),value=TRUE)
project_root<-normalizePath(file.path(dirname(sub('^--file=','',entry)),'..'))
source(file.path(project_root,'R/project.R'))
default_root<-if(dir.exists(file.path(project_root,'release/bergstrom-bayesNB')))file.path(project_root,'release/bergstrom-bayesNB')else project_root; p<-parse_options(commandArgs(TRUE),list(root=default_root))$options;root<-normalizePath(p$root)
paths<-list.files(root,all.files=TRUE,recursive=TRUE,full.names=TRUE);paths<-paths[!dir.exists(paths)&!grepl('/\\.git/',paths)&basename(paths)!='.DS_Store']
rel<-substring(paths,nchar(root)+2L)
if(any(grepl('(^|/)(output|tmp|provenance|\\.venv|__pycache__)(/|$)|\\.(py|pyc|pyo|ipynb|docx|rds|zip|pem|key)$|/draws[^/]*\\.csv$|/\\.env($|\\.)|(^|/)\\.DS_Store$',rel,ignore.case=TRUE)))stop('Unpublishable path')
stopifnot(identical(list.files(file.path(root,'model-metadata')),'bergstrom-bayesNB.yml'),
 identical(list.dirs(file.path(root,'model-output'),recursive=FALSE,full.names=FALSE),'bergstrom-bayesNB'),
 identical(rel[grepl('\\.pdf$',rel)],'docs/negative_binomial_methods.pdf'),
 setequal(list.files(file.path(root,'tests'),pattern='\\.R$'),c('test_bayesian.R','test_evaluation.R','test_submission.R')))
for(path in paths[!grepl('\\.pdf$',paths)]) {
 text<-paste(readLines(path,warn=FALSE),collapse='\n')
 ids<-regmatches(text,gregexpr('bergstrom-[[:alnum:]_+]+',text))[[1]]
 if(any(ids!='bergstrom-bayesNB'))stop(paste('Unexpected model identifier:',path))
 if(grepl('/Users/[A-Za-z0-9_.-]+/|/home/[A-Za-z0-9_.-]+/|[A-Za-z0-9_.%+-]+@(gmail|outlook|hotmail|yahoo)[.]com',text,perl=TRUE))stop(paste('Private context:',path))
 if(grepl('gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}|-----BEGIN [A-Z ]*PRIVATE KEY-----',text,perl=TRUE))stop(paste('Credential pattern:',path))
}
for(path in paths[grepl('\\.R$',paths)])invisible(parse(path))
for(path in paths[grepl('\\.yml$',paths)])invisible(yaml::read_yaml(path))
sources<-read_json_r(file.path(root,'data/sources.json'))
for(x in sources$files)stopifnot(file.exists(file.path(root,x$path)),sha256_file(file.path(root,x$path))==x$sha256)
cat('Publication audit passed:',length(paths),'current-model files.\n')
