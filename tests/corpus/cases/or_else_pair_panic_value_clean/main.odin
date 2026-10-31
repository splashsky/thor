package main
f :: proc() -> (int, bool) { return 1, true }
main :: proc() { _ = f() or_else panic("error") }
