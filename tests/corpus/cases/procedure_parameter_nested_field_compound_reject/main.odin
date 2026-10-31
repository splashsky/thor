package main
B :: struct { a: int }
S :: struct { b: B }
f :: proc(x: S) { x . b . a += 1 }
main :: proc() {}
