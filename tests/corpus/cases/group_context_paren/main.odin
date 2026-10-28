package main
a :: proc(x:[1]int) {}
b :: proc(x:[1]bool) {}
f :: proc{a,b}
main :: proc() { f((({1}))) }
