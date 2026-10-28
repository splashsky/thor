package main
f :: proc(a: b32) { S :: struct {x: int}; s := S{a == a}; _ = s }
main :: proc() {}
