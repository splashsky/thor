package main
g :: proc() {}
f :: proc(p: int = ((g()))) {}
main :: proc() {}
