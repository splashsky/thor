package main
f :: proc(a: [2][2]int = {0 = {1}, 1 = {1, 2}}) {}
main :: proc() { f() }
