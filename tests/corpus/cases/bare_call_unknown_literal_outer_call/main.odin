package main
f :: proc(a: int) -> int { return a }
g :: proc(x: bool) {}
main :: proc() { g(f(b = {1})) }
