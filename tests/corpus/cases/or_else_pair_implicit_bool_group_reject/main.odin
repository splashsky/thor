package main
f :: proc() -> (bool, bool) { return true, true }
main :: proc() { _ = f() or_else (.Missing) }
