package main
S :: struct {x: int}
f :: proc() -> (S, bool) { return {}, true }
main :: proc() { _ = f() or_else .Missing }
