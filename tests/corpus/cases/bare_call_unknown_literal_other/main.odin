package main
f :: proc(a: int) {}
main :: proc() { f(b = {1}, c = nope) }
