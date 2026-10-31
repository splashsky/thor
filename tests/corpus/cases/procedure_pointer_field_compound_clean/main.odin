package main
S :: struct { a: int }
f :: proc(x: ^S) { x.a += 1 }
main :: proc() {}
