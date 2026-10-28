package main
f :: proc(a: [1]int) {}
main :: proc() { f(a = {1}, a = {true}) }
