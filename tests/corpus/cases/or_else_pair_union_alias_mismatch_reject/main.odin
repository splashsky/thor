package main
U :: union {^int, string}
V :: U
f :: proc() -> (V, bool) { x: V; return x, true }
main :: proc() { _ = f() or_else 1 }
