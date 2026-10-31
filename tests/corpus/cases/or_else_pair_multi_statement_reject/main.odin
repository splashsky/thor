package main
f :: proc() -> (int, bool) { return 1, true }
g :: proc() -> (int, int) { return 1, 2 }
main :: proc() { f() or_else g() }
