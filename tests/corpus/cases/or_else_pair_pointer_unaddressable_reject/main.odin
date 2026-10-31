package main
f :: proc() -> (^int, bool) { return nil, true }
main :: proc() { _ = f() or_else int(1) }
