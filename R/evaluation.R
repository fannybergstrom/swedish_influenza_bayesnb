# Matched evaluation of frozen forecasts; outcomes are read only by scoring.
read_scores_r <- function(path) read.csv(path,stringsAsFactors=FALSE,check.names=FALSE)
write_scores_r <- function(x,path) {dir.create(dirname(path),recursive=TRUE,showWarnings=FALSE);write.csv(x,path,row.names=FALSE,na='')}
interval_statistics_r <- function(y,q) {
 if(any(!is.finite(q))||any(diff(q)<0))stop('Invalid predictive quantiles')
 wis<-.5*abs(y-q[['500']]);extra<-list()
 for(level in c(50,80,95)) {
  a<-1-level/100;lo<-q[[sprintf('%03d',as.integer(round(500*(1-level/100))))]];hi<-q[[sprintf('%03d',as.integer(round(1000-500*(1-level/100))))]]
  width<-hi-lo;score<-width+2/a*max(lo-y,0)+2/a*max(y-hi,0)
  wis<-wis+a/2*score;extra[[paste0('covered',level)]]<-as.integer(lo<=y&&y<=hi);extra[[paste0('width',level)]]<-width
 }
 c(list(wis=wis/3.5),extra)
}
metric_rows_r <- function(rows) {
 out<-list()
 for(loc in c('all',LOCATIONS))for(h in c('all',as.character(0:3))) {
  z<-rows[(loc=='all'|rows$location==loc)&(h=='all'|as.character(rows$horizon)==h),,drop=FALSE]
  if(!nrow(z))next
  r<-data.frame(location=loc,horizon=h,n=nrow(z),rmse=sqrt(mean(z$error^2)),mae=mean(abs(z$error)),bias=mean(z$error))
  for(field in c('wis','covered50','covered80','covered95','width50','width80','width95'))r[[field]]<-if(field%in%names(z))mean(z[[field]])else NA_real_
  r$median_mae<-if('predictive_median'%in%names(z))mean(abs(z$predictive_median-z$observed))else NA_real_
  out[[length(out)+1L]]<-r
 }
 do.call(rbind,out)
}
task_key_r <- function(x) do.call(paste,c(x[c('reference_date','location','horizon')],sep='/'))
matched_records_r <- function(raw,truth) {
 if(anyDuplicated(task_key_r(raw)))stop('Duplicate forecast tasks')
 raw$horizon<-as.integer(raw$horizon)
 if(any(!raw$horizon%in%0:3)||any(!raw$location%in%LOCATIONS))stop('Invalid task')
 end<-as.character(as.Date(raw$reference_date)+7*raw$horizon)
 key<-paste(truth$location,truth$target_end_date)
 if(anyDuplicated(key))stop('Duplicate truth')
 y<-truth$value[match(paste(raw$location,end),key)]
 if(any(!is.finite(y))||any(!is.finite(raw$mean)|raw$mean<0)||any(raw$max_rhat>1.01))stop('Invalid forecast, outcome or diagnostic')
 out<-data.frame(reference_date=raw$reference_date,location=raw$location,horizon=raw$horizon,
 target_end_date=end,forecast=round(raw$mean,6),observed=y)
 out$error<-out$forecast-y
 if('persistence'%in%names(raw))out$persistence<-raw$persistence
 qcols<-sort(grep('^pred_q[0-9]{3}$',names(raw),value=TRUE))
 if(!all(paste0('pred_q',c('025','100','250','500','750','900','975'))%in%qcols))stop('Missing predictive quantiles')
 stats<-lapply(seq_len(nrow(raw)),function(i){q<-unlist(raw[i,qcols]);names(q)<-substring(qcols,7);interval_statistics_r(y[i],q)})
 out$predictive_median<-raw$pred_q500
 out$wis<-vapply(stats,function(s)s$wis,numeric(1))
 if('alpha_median'%in%names(raw))out$alpha_median<-raw$alpha_median
 for(n in c('covered50','width50','covered80','width80','covered95','width95'))out[[n]]<-vapply(stats,function(s)s[[n]],numeric(1))
 out
}
check_grid_r <- function(rows,refs) {
 expected<-expand.grid(reference_date=refs,location=LOCATIONS,horizon=0:3,stringsAsFactors=FALSE)
 if(anyDuplicated(task_key_r(rows))||!setequal(task_key_r(rows),task_key_r(expected)))stop('Incomplete matched task grid')
 invisible(TRUE)
}
