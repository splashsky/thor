package main
f :: proc() -> (typeid, bool) { return nil, true }
main :: proc() { _ = f() or_else 0.0 }
