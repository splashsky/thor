package main
f :: proc() -> (int, bool) { return 1, true }
main :: proc() { b: bool; f() or_else b }
