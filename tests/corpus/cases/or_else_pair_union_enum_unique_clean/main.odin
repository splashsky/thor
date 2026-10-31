package main
E :: enum {A, B}
F :: enum {A, C}
U :: union {E, F}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else .B }
