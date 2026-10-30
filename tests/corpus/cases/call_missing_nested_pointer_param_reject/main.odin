package main
S :: struct {x: int}
f :: proc(a: ^^S) {}
main :: proc() { f() }
