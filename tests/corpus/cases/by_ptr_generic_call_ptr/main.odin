package main
f :: proc(#by_ptr p:$T) {}
use :: proc() {p:^int; f(p)}
main :: proc() {}
