package main
f :: proc() -> (int, bool) { return 1, true }
g :: proc() -> int { defer _ = f() or_return; return 0 }
main :: proc() {}
