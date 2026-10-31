package main
f :: proc() -> (int, bool) { return 1, true }
main :: proc() { b: bool; _ = f() or_else b }
