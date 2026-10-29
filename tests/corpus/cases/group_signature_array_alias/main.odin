package main
A :: int
a :: proc(x: []A) {}
b :: proc(x: []bool) {}
f :: proc{a, b}
main :: proc() { f(nil) }
