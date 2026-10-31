package main
f :: proc() -> (cstring, bool) { return nil, true }
main :: proc() { _ = f() or_else 0 }
