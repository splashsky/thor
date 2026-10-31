package main
f :: proc() -> (any, bool) { return nil, true }
main :: proc() { _ = f() or_else .Missing }
