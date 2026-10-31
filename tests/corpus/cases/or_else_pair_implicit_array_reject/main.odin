package main
f :: proc() -> ([2]int, bool) { return {}, true }
main :: proc() { _ = f() or_else .Missing }
