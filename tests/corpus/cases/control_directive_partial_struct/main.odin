package main
S::struct #all_or_none {x,y:int}
main::proc(){s:=#partial S{x=1};_=s}
