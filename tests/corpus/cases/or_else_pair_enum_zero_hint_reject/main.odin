package main
E :: enum {A, B}
f :: proc() -> (E, bool) { x: E; return x, true }
main :: proc() { _ = f() or_else 0 }
