package main
f :: proc(#no_capture p:$T) {}
use :: proc(){x:^int; f(1); f(x)}
main :: proc() {}
