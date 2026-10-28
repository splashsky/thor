package main
f :: proc(#by_ptr p:$T) { missing() }
use :: proc() {p:^int; f(p)}
main :: proc() {}
