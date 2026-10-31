package main
empty :: proc() {}
f :: proc(x, y: int) { x, y = empty() }
main :: proc() {}
