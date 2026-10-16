package main
f::proc(x:$T){g::proc()->int #optional_ok {return 1};g()}
main::proc(){f(1)}
