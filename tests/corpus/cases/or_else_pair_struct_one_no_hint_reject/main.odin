package main
S :: struct {x: int}
f :: proc() -> (S, bool) { x: S; return x, true }
main :: proc() { _ = f() or_else 1 }
