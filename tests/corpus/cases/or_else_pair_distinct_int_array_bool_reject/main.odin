package main
D :: distinct int
A :: distinct [2]D
f :: proc() -> (A, bool) { x: A; return x, true }
main :: proc() { _ = f() or_else false }
