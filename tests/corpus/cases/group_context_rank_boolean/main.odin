package main
a :: proc(x:[1]int,y:bool) {}
b :: proc(x:[1]bool,y:int) {}
f :: proc{a,b}
main :: proc() { f({false}, false) }
