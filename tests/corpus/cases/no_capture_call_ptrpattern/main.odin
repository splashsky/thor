package main
f :: proc(#no_capture p:^$T) {}
use :: proc(){x:^int;f(x)}
main :: proc() {}
