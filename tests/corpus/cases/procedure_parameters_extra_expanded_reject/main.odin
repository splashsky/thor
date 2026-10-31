package main
triple :: proc() -> (int, int, int) { return 1, 2, 3 }
f :: proc(x, y: int) { x, y = triple() }
main :: proc() {}
