package main
a :: proc(x:[1]int) {}
b :: proc(x:int,y:bool) {}
f :: proc{a,b}
main :: proc() { f({true}) }
