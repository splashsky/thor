package main
D :: distinct int
f :: proc() -> (D, bool) { x: D; return x, true }
main :: proc() { _ = f() or_else .Missing }
