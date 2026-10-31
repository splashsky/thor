package main
pair :: proc() -> (int, int) { return 1, 2 }
f :: proc(x, y: int) { x, y = pair(), 3 }
main :: proc() {}
