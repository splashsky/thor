package main
f :: proc() -> (rawptr, bool) { return nil, true }
main :: proc() { _ = f() or_else 1 }
