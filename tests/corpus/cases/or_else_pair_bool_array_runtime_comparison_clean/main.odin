package main
f :: proc() -> ([2]bool, bool) { x: [2]bool; return x, true }
main :: proc() { b: bool; _ = f() or_else b == true }
