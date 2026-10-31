package main
E :: enum {A, B}
D :: distinct E
f :: proc() -> (D, bool) { x: D; return x, true }
main :: proc() { _ = f() or_else "A" }
