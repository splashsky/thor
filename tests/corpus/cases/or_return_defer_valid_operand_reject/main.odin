package main
f :: proc() -> (int, bool) { return 1, true }
g :: proc() -> bool { defer _ = f() or_return; return false }
main :: proc() {}
