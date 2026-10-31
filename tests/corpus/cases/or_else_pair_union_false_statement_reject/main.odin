package main
U :: union {int, string}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { f() or_else false }
