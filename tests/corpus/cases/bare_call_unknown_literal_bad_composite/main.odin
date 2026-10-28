package main
f :: proc(a: [1]int) {}
main :: proc() { f(a = {true}, b = {1}) }
