package main
E :: enum {A, B}
U :: distinct union {E, int}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else .Missing }
