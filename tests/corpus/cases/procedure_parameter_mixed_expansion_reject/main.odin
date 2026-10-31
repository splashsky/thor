package main
pair :: proc() -> (int, int) { return 1, 2 }
f :: proc(x, y, z: int) { x, y, z = pair(), 3 }
main :: proc() {}
