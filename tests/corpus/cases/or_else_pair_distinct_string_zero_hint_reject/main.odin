package main
S :: distinct string
f :: proc() -> (S, bool) { x: S; return x, true }
main :: proc() { _ = f() or_else 0.0 }
