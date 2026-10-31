package main
f :: proc() -> (int, bool) { return 1, true }
g :: proc() {}
main :: proc() { _ = f() or_else g() }
