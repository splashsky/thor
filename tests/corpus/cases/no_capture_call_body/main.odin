package main
f :: proc(#no_capture p:$T) { missing() }
use :: proc(){f(1)}
main :: proc() {}
