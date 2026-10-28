package main
f :: proc(x: int = 0, a: [1]int = {}) {}
main :: proc() { f(a = {true}) }
