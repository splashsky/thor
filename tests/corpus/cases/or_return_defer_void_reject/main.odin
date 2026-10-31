package main
f :: proc() -> (int, bool) { return 1, true }
g :: proc() { defer _ = f() or_return }
main :: proc() {}
