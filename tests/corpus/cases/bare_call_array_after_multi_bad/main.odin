package main
g :: proc() -> (int, bool) { return 1, true }
f :: proc(x: int, y: bool, a: [1]int) {}
main :: proc() { f(g(), {true}) }
