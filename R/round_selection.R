select_round_r <- function(hub_root,now=Sys.time(),model_id='bergstrom-bayesNB',output_root='model-output') {
 now<-parse_timestamp(now);reference<-next_reference_date(now);cutoff<-reference-7
 rows<-read_hub_table(file.path(hub_root,'target-data/time-series.csv'),cutoff)
 current<-rows[rows$target_end_date==cutoff&rows$location%in%LOCATIONS,,drop=FALSE]
 ready<-nrow(current)==length(LOCATIONS)&&all(current$status=='available')
 if(ready&&'official_release_time'%in%names(current))ready<-all(vapply(current$official_release_time,function(t)as.numeric(parse_timestamp(t))<=as.numeric(now),logical(1)))
 deadline<-as.POSIXct(paste(reference,'23:59:59'),tz='Europe/Stockholm')
 ready<-ready&&as.numeric(now)<=as.numeric(deadline)
 output<-file.path(output_root,model_id,paste0(reference,'-',model_id,'.csv'))
 list(reference_date=as.character(reference),cutoff=as.character(cutoff),ready=tolower(as.character(ready)),output=output,exists=tolower(as.character(file.exists(output))))
}
