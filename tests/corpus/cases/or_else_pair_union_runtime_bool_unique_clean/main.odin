package main
U :: union {int, b32}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { b: bool; _ = f() or_else b == true }
