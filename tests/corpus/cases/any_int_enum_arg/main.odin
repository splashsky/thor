package main
E :: enum { A }
f :: proc(#any_int x: int) {}
main :: proc() { x: E = .A; f(x) }
