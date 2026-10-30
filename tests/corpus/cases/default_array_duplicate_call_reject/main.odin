package main
f :: proc(a: [1]int = {0 = 1, 0 = 2}) {}
main :: proc() { f() }
