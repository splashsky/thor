package main
A :: int
a :: proc(x: A, y: i32) {}
b :: proc(x: i32, y: A) {}
f :: proc{a, b}
main :: proc() { f(1, 1) }
