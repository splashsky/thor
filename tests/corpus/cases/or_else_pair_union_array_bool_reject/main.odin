package main
U :: union {[2]int, string}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else false }
