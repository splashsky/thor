package main
f :: proc(#no_capture p:$T) {}
use :: proc(){f(1)}
main :: proc() {}
