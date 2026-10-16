package main
outer::proc(x:$T){f::proc(#no_alias a,b:int){};f(1,2)}
main::proc(){outer(1)}
