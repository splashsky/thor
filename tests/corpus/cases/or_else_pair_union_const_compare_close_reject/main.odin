package main
U :: union {int, string}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else true == false }
