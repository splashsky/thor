package main
none :: proc() {}
f :: proc(a: [2]int = {none() = 1, 0 = true}) {}
main :: proc() { f() }
