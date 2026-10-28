package main
f :: proc(a: [2]int, b: [1]bool) {}
main :: proc() { f(b = {2}, a = {1, 2}) }
