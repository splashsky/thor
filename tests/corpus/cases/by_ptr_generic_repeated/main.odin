package main
f :: proc(#by_ptr p:$T) {}
use :: proc() {a:^int; b:^f32; f(a); f(b)}
main :: proc() {}
