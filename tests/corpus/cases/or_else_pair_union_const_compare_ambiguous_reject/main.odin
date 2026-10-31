package main
D :: distinct bool
U :: union {bool, D}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else (true == false) }
