package main
f :: proc() -> ([2][3]u8, bool) { x: [2][3]u8; return x, true }
main :: proc() { _ = f() or_else true }
