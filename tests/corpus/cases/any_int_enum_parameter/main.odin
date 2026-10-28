package main
E :: enum { A }
f :: proc(#any_int x: E) {}
main :: proc() { f(.A) }
