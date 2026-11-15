#!/usr/bin/env Rscript
entry<-grep('^--file=',commandArgs(FALSE),value=TRUE)
project_root<-normalizePath(file.path(dirname(sub('^--file=','',entry)),'..'))
for(p in c('project','bayesian_model','round_selection'))source(file.path(project_root,'R',paste0(p,'.R')))
p<-parse_options(commandArgs(TRUE),list(hub_root=file.path(project_root,'data/hub-live'),model_id='bergstrom-bayesNB',output_root='model-output'))$options
out<-select_round_r(p$hub_root,model_id=p$model_id,output_root=p$output_root)
lines<-paste0(names(out),'=',unlist(out));cat(paste(lines,collapse='\n'),'\n',sep='')
if(nzchar(Sys.getenv('GITHUB_OUTPUT')))write(lines,Sys.getenv('GITHUB_OUTPUT'),append=TRUE)
