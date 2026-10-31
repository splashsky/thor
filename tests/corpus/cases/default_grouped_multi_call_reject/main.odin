package main
g :: proc() -> (int, int) { return 1, 2 }
f :: proc(p: int = (g())) {}
main :: proc() {}
