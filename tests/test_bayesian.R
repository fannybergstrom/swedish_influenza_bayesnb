source('R/bayesian_model.R');source('R/bayesian_fitting.R');source('R/project.R')
fixture<-read_json_r('tests/fixtures/prepared-data.json')
summary_vector<-function (d) 
{
    s <- d$stan_data
    c(N = s$N, P = s$P, offset_forecast = s$offset_forecast, 
        intercept_sd = s$intercept_sd, beta_sd = s$beta_sd, log_alpha_mean = s$log_alpha_mean, 
        log_alpha_sd = s$log_alpha_sd, setNames(s$x_forecast, 
            paste0("query.", d$feature_names)), setNames(d$center, 
            paste0("center.", d$feature_names)), setNames(d$scale, 
            paste0("scale.", d$feature_names)), setNames(colSums(s$X), 
            paste0("sum.", d$feature_names)), setNames(colSums(s$X^2), 
            paste0("sum2.", d$feature_names)), setNames(as.numeric(s$X[1, 
            ]), paste0("first.", d$feature_names)), setNames(as.numeric(s$X[nrow(s$X), 
            ]), paste0("last.", d$feature_names)))
}
for(key in names(fixture$cases)) {
 v<-strsplit(key,'/',fixed=TRUE)[[1]];r<-load_round_r(if(v[1]=='2026-11-15')'data/hub-live'else'data/hub-snapshot',v[1])
 d<-prepare_stan_data(r,v[2],as.integer(v[3]));stopifnot(!d$fallback,max(d$targets)<=r$cutoff,
  qr(cbind(1,d$stan_data$X))$rank==d$stan_data$P+1,d$stan_data$P==20+4*(v[2]!='SE')-(v[3]=='0'))
 expected<-fixture$cases[[key]]
 stopifnot(max(abs(summary_vector(d)-unlist(expected$summary)))<fixture$numeric_tolerance,identical(d$feature_names,unlist(expected$feature_names)),
  digest::digest(d$stan_data$y,algo='sha256')==expected$outcome_sha256,digest::digest(d$targets,algo='sha256')==expected$target_sha256)
 poisoned<-r;for(loc in LOCATIONS)poisoned$values[[loc]][as.character(r$reference)]<-1e8
 stopifnot(identical(d$stan_data,prepare_stan_data(poisoned,v[2],as.integer(v[3]))$stan_data))
}
r<-load_round_r('data/hub-live','2026-11-15');hole<-r$values;hole$SE<-hole$SE[names(hole$SE)!=as.character(r$cutoff-21)]
stopifnot(identical(features_r(r$values,'SE',r$cutoff,1),features_r(hole,'SE',r$cutoff,1)))
tiny<-r;tiny$values<-lapply(tiny$values,function(x)tail(x[order(names(x))],3));stopifnot(prepare_stan_data(tiny,'SE',0)$fallback)
a<-array(0,c(100,4,3),dimnames=list(NULL,NULL,c('divergent__','treedepth__','energy__')));for(chain in 1:4)a[,chain,'energy__']<-rep(c(1,2),50)
fake<-list(summary=function(...)data.frame(rhat=1.001,ess_bulk=800,ess_tail=700),sampler_diagnostics=function(...)a)
stopifnot(sampling_diagnostics(fake)$pass);a[1,1,'divergent__']<-1;stopifnot(!sampling_diagnostics(fake)$pass)
fake$summary<-function(...)data.frame(rhat=1.02,ess_bulk=800,ess_tail=700);stopifnot(!sampling_diagnostics(fake)$pass)
stopifnot(weekly_correlations(as.Date(c('2026-01-04','2026-01-11','2026-01-25','2026-02-01')),1:4,1)$pairs==2)
cat('36 preparation fixtures, cutoff/rank, missingness and sampling gates passed.\n')
