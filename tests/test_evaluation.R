source('R/project.R');source('R/bayesian_model.R');source('R/evaluation.R')
q<-setNames(c(0,2,4,5,6,8,10),c('025','100','250','500','750','900','975'))
stopifnot(abs(interval_statistics_r(5,q)$wis-1.35/3.5)<1e-12,abs(interval_statistics_r(12,q)$wis-16.85/3.5)<1e-12)
x<-read.csv('reports/evaluation/metrics.csv',stringsAsFactors=FALSE);x<-x[x$location=='all'&x$horizon=='all',]
stopifnot(x$n==396,abs(x$rmse-254.531113567048)<1e-8,abs(x$mae-102.789544068182)<1e-8,abs(x$wis-51.3643398268398)<1e-8,abs(x$covered95-.952020202020202)<1e-12)
hashes<-read_json_r('tests/fixtures/forecast-files.json');for(n in names(hashes))stopifnot(sha256_file(file.path('model-output/bergstrom-bayesNB',n))==hashes[[n]])
cat('Current-model scoring and all 34 forecast checksums passed.\n')
