package main
f :: proc(a: int) -> int { return a }
main :: proc() { _ = f(b = {1}) + true }
