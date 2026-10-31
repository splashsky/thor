package main
f :: proc() -> (int, bool) { return 1, true }
main :: proc() { defer _ = f() or_continue MissingLabel }
