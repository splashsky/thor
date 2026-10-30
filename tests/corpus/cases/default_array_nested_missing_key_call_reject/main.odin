package main
f :: proc(a: [2][2]int = {{Missing = 1}, {1, 2}}) {}
main :: proc() { f() }
