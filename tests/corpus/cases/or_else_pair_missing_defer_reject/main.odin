package main
f :: proc() -> (int, bool) { return 1, true }
main :: proc() { defer f() or_else Missing }
