package main
pair :: proc() -> (int, bool) { return 1, true }
f :: proc(x, y: int) { x, y = pair() }
main :: proc() {}
