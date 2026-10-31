package main
S :: struct { a: int }
f :: proc(x: S) { x /* comment */ . a = 1 }
main :: proc() {}
