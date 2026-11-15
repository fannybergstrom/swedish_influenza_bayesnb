# Shared project I/O and command-line helpers.
sha256_file <- function(path) digest::digest(file=path,algo='sha256')
write_json_r <- function(x,path) {
 dir.create(dirname(path),recursive=TRUE,showWarnings=FALSE)
 jsonlite::write_json(x,path,pretty=TRUE,auto_unbox=TRUE,digits=16,na='null')
}
read_json_r <- function(path,simplify=FALSE) jsonlite::read_json(path,simplifyVector=simplify)
parse_options <- function(args,defaults,flags=character()) {
 files<-character();i<-1L;seen<-character()
 while(i<=length(args)) {
  if(!startsWith(args[i],'--')){files<-c(files,args[i]);i<-i+1L;next}
  key<-gsub('-','_',substring(args[i],3))
  if(!key%in%names(defaults)||key%in%seen)stop(paste('Unknown or duplicate option:',args[i]))
  seen<-c(seen,key)
  if(key%in%flags){defaults[[key]]<-TRUE;i<-i+1L}else {
   if(i==length(args))stop(paste('Missing value:',args[i]))
   defaults[[key]]<-args[i+1L];i<-i+2L
  }
 }
 list(options=defaults,files=files)
}
next_reference_date <- function(now=Sys.time()) {
 today<-as.Date(format(now,'%Y-%m-%d',tz='Europe/Stockholm'))
 today+(7L-as.integer(format(today,'%w')))%%7L
}
parse_timestamp <- function(x) {
 if(inherits(x,'POSIXt'))return(as.POSIXct(x))
 if(!grepl('(Z|[+-][0-9]{2}:?[0-9]{2})$',x))stop('Timestamp must include a timezone')
 x<-sub('Z$','+0000',x);x<-sub('([+-][0-9]{2}):([0-9]{2})$','\\1\\2',x)
 value<-as.POSIXct(strptime(x,'%Y-%m-%dT%H:%M:%OS%z',tz='UTC'))
 if(is.na(value))stop('Invalid timestamp')
 value
}
