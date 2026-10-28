package main
f :: proc(a: [1]int) {}
main :: proc() { f(b = {bad}) }
