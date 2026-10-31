package main
pair :: proc() -> (int, int) { return 1, 2 }
f :: proc(x: int) { x = pair() }
main :: proc() {}
