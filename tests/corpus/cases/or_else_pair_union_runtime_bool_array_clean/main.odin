package main
U :: union {[2]bool, int}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { b: bool; _ = f() or_else b == true }
