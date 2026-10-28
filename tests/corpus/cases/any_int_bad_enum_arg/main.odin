package main
E :: enum { A }
f :: proc(#any_int x: E) {}
main :: proc() { x: int = 3; f(x) }
