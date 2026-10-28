package main
f :: proc(a: int) {}
main :: proc() { f(a = 1, a = 2, b = {1}) }
