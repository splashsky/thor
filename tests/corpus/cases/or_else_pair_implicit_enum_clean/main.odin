package main
E :: enum {A, B}
f :: proc() -> (E, bool) { return .A, true }
main :: proc() { _ = f() or_else .A }
