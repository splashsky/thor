package main
f :: proc(a: [2]int, b: [1]bool) {}
main :: proc() { f(b = {true}, a = {1, 2}) }
