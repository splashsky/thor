package main
f :: proc(#by_ptr p:$T) {}
main :: proc() { x:^int; f(x); f(1) }
