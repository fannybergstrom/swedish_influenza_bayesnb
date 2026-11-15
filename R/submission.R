# R checks for the published hub metadata schema and forecast contract.
HUB_COLUMNS<-c('reference_date','target','horizon','location','output_type','output_type_id','value')
read_metadata_r <- function(path) yaml::read_yaml(path,handlers=list(seq=function(x)as.list(x)))
validate_schema_r <- function(value,schema,path='$') {
 supported<-c('$schema','title','description','type','properties','required','additionalProperties','items','minItems','maxItems','minLength','maxLength','pattern','const','enum')
 unknown<-setdiff(names(schema),supported)
 if(length(unknown))return(paste(path,'unsupported schema keyword',paste(unknown,collapse=',')))
 errors<-character()
 type_ok<-function(type)switch(type,
  object=is.list(value)&&(!is.null(names(value))||length(value)==0),
  array=is.list(value)&&is.null(names(value)),
  string=is.character(value)&&length(value)==1&&!is.na(value),
  boolean=is.logical(value)&&length(value)==1&&!is.na(value),
  number=is.numeric(value)&&length(value)==1&&is.finite(value),
  integer=is.numeric(value)&&length(value)==1&&is.finite(value)&&value==floor(value),
  'null'=is.null(value),FALSE)
 if(!is.null(schema$type)&&!any(vapply(unlist(schema$type),type_ok,logical(1))))return(paste(path,'has invalid type'))
 if('const'%in%names(schema)&&!identical(value,schema$const))errors<-c(errors,paste(path,'does not match required constant'))
 if(!is.null(schema$enum)&&!any(vapply(schema$enum,identical,logical(1),value)))errors<-c(errors,paste(path,'is outside enum'))
 if(is.character(value)&&length(value)==1) {
  if(!is.null(schema$minLength)&&nchar(value)<schema$minLength)errors<-c(errors,paste(path,'is too short'))
  if(!is.null(schema$maxLength)&&nchar(value)>schema$maxLength)errors<-c(errors,paste(path,'is too long'))
  if(!is.null(schema$pattern)&&!grepl(schema$pattern,value,perl=TRUE))errors<-c(errors,paste(path,'does not match pattern'))
 }
 if(identical(schema$type,'array')) {
  if(!is.null(schema$minItems)&&length(value)<schema$minItems)errors<-c(errors,paste(path,'has too few items'))
  if(!is.null(schema$maxItems)&&length(value)>schema$maxItems)errors<-c(errors,paste(path,'has too many items'))
  if(!is.null(schema$items))for(i in seq_along(value))errors<-c(errors,validate_schema_r(value[[i]],schema$items,paste0(path,'[',i,']')))
 }
 if(identical(schema$type,'object')) {
  missing<-setdiff(unlist(schema$required),names(value))
  if(length(missing))errors<-c(errors,paste(path,'missing',paste(missing,collapse=',')))
  extra<-setdiff(names(value),names(schema$properties))
  if(identical(schema$additionalProperties,FALSE)&&length(extra))errors<-c(errors,paste(path,'unknown fields',paste(extra,collapse=',')))
  for(n in intersect(names(value),names(schema$properties)))errors<-c(errors,validate_schema_r(value[[n]],schema$properties[[n]],paste0(path,'.',n)))
 }
 errors
}
validate_metadata_r <- function(path,schema_path) {
 x<-read_metadata_r(path);errors<-validate_schema_r(x,read_json_r(schema_path))
 if(!identical(x$model_id,paste0(x$team_abbr,'-',x$model_abbr)))errors<-c(errors,'model_id must combine team_abbr and model_abbr')
 if(basename(path)!=paste0(x$model_id,'.yml'))errors<-c(errors,'Metadata filename must match model_id')
 if(!is.null(x$code_repository)&&nzchar(x$code_repository)&&(is.null(x$code_license)||!nzchar(x$code_license)))errors<-c(errors,'code_license is required with a code repository')
 if(length(errors))stop(paste(errors,collapse='; '))
 x
}
validate_forecast_r <- function(path,metadata_root='model-metadata',schema_path='data/hub-snapshot/hub-config/model-metadata-schema.json',
                                require_all=TRUE,check_deadline=FALSE,submitted_at=Sys.time(),source_data=NULL) {
 parts<-regmatches(basename(path),regexec('^([0-9]{4}-[0-9]{2}-[0-9]{2})-([A-Za-z0-9_+]+-[A-Za-z0-9_+]+)\\.csv$',basename(path)))[[1]]
 if(length(parts)!=3)stop('Invalid submission filename')
 ref<-as.Date(parts[2],format='%Y-%m-%d');id<-parts[3]
 if(is.na(ref)||format(ref,'%Y-%m-%d')!=parts[2]||format(ref,'%w')!='0')stop('Reference date must be Sunday')
 if(basename(dirname(path))!=id)stop('Submission directory must match model identifier')
 historical<-ref>=as.Date('2025-10-05')&&ref<=as.Date('2026-05-17')
 live<-ref>=as.Date('2026-10-04')&&ref<=as.Date('2027-05-23')
 if(!historical&&!live)stop('Reference is outside configured hub rounds')
 meta<-validate_metadata_r(file.path(metadata_root,paste0(id,'.yml')),schema_path)
 rows<-read.csv(path,colClasses='character',stringsAsFactors=FALSE,check.names=FALSE,na.strings=character())
 if(!identical(names(rows),HUB_COLUMNS)||!nrow(rows))stop('Invalid submission columns or empty file')
 if(anyNA(rows)||any(rows$reference_date!=as.character(ref))||any(rows$target!='weekly incident influenza cases')||
    any(rows$output_type!='mean')||any(!rows$output_type_id%in%c('','NA')))stop('Invalid forecast fields')
 if(any(!rows$location%in%LOCATIONS)||any(!grepl('^[0-3]$',rows$horizon)))stop('Invalid location or non-integer horizon')
 for(loc in unique(rows$location))if(!identical(sort(as.integer(rows$horizon[rows$location==loc])),0:3))stop('Each location requires horizons0-3 exactly once')
 if((require_all||historical)&&!setequal(unique(rows$location),LOCATIONS))stop('All three forecast locations are required')
 values<-suppressWarnings(as.numeric(rows$value))
 if(any(!is.finite(values)|values<0))stop('Forecast values must be finite and nonnegative')
 now<-parse_timestamp(submitted_at)
 if(live&&check_deadline&&as.numeric(now)>as.numeric(as.POSIXct(paste(ref,'23:59:59'),tz='Europe/Stockholm')))stop('Submission deadline has passed')
 if(!is.null(source_data)) {
  data<-read_hub_table(source_data,ref-7)
  if(!all(vapply(LOCATIONS,function(loc)any(data$location==loc&data$target_end_date==ref-7&data$status=='available'),logical(1))))stop('Current input data are incomplete or stale')
  if('official_release_time'%in%names(data)) {
   current<-data[data$target_end_date==ref-7&data$location%in%LOCATIONS,,drop=FALSE]
   if(any(vapply(current$official_release_time,function(t)as.numeric(parse_timestamp(t))>as.numeric(now),logical(1))))stop('Input release is after submission time')
  }
 }
 list(path=normalizePath(path),model_id=id,reference_date=as.character(ref),status=if(any(values>100000))'WARN'else'PASS',
      accepted_locations=sort(unique(rows$location)),rejected_locations=list(),findings=if(any(values>100000))'High count requires manual review'else list(),
      validator='R project checks plus published hub R validator')
}
write_forecast_r <- function(rows,reference,model_id,output_root) {
 folder<-file.path(output_root,model_id);dir.create(folder,recursive=TRUE,showWarnings=FALSE)
 path<-file.path(folder,paste0(reference,'-',model_id,'.csv'))
 rows<-rows[HUB_COLUMNS];rows$value<-sprintf('%.6f',as.numeric(rows$value))
 write.csv(rows,paste0(path,'.tmp'),row.names=FALSE,na='')
 if(!file.rename(paste0(path,'.tmp'),path))stop('Cannot save forecast')
 path
}
