package main
A :: distinct [2]int
f :: proc() -> (A, bool) { x: A; return x, true }
main :: proc() { b: bool; _ = f() or_else !b }
