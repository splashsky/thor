package main
U :: union {bool, b32}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else true == false }
