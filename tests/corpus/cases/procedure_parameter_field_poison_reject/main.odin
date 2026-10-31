package main
S :: struct { a: int }
f :: proc(x: S) { x.a = missing }
main :: proc() {}
