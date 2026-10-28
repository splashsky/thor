package main
a :: proc(x:[1]int) {}
b :: proc(y:bool) {}
f :: proc{a,b}
main :: proc() { f(z = {1}) }
