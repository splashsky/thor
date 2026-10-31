package main
E :: enum {Alpha, Beta, Gamma}
f :: proc() -> (E, bool) { x: E; return x, true }
main :: proc() { _ = f() or_else .Missing }
