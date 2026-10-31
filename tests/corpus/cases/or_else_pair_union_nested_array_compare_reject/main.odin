package main
U :: union {[2][3]u8, string}
f :: proc() -> (U, bool) { x: U; return x, true }
main :: proc() { _ = f() or_else true == false }
