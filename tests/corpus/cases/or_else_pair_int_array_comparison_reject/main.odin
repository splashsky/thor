package main
f :: proc() -> ([2]int, bool) { x: [2]int; return x, true }
main :: proc() { _ = f() or_else 1 == 2 }
