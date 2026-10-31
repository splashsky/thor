package main
A :: struct { a: int }
B :: struct { a: int }
f :: proc(q: A, p: B = q) {}
main :: proc() {}
