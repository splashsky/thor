package main
f :: proc() -> (string, bool) { return "", true }
main :: proc() { _ = f() or_else 1 }
