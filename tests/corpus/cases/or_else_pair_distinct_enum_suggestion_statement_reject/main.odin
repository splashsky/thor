package main
E :: enum {Alpha, Beta, Gamma}
D :: distinct E
f :: proc() -> (D, bool) { x: D; return x, true }
main :: proc() { f() or_else .Gama }
