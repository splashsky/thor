package main
many :: proc() -> (int, int) { return 0, 0 }
f :: proc(a: [2]int = {many() = 1}) {}
main :: proc() { f() }
