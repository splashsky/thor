package main
f :: proc() -> (^int, bool) { return nil, true }
main :: proc() { i: int; _ = f() or_else i }
