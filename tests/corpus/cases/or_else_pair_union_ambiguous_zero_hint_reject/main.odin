package main
U :: union {f32, f64}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else 0 }
