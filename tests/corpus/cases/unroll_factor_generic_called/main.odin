package main
f::proc(x:$T){#unroll(x) for i in 0..<3 {_=i}}
main::proc(){f(2)}
