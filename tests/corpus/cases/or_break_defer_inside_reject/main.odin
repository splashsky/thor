package main
f :: proc() -> (int, bool) { return 1, true }
main :: proc() { for { defer _ = f() or_break; break } }
