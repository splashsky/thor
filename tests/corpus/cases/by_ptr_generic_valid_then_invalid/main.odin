package main
f :: proc(#by_ptr p:$T) {}
main :: proc() { x:^int; f(1); f(x) }
