package main
a :: proc(x:[1]int) {}
b :: proc(x:[2]int) {}
f :: proc{a,b}
main :: proc() { f({true}) }
