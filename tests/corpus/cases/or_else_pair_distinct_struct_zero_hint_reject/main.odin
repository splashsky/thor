package main
S :: struct {x: int}
D :: distinct S
f :: proc() -> (D, bool) { x: D; return x, true }
main :: proc() { _ = f() or_else 0.0 }
