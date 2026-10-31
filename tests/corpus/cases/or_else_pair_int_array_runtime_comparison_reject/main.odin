package main
f :: proc() -> ([2]int, bool) { x: [2]int; return x, true }
main :: proc() { b: bool; _ = f() or_else b == true }
