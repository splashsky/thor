package main
A :: int
a :: proc(x: ^A) -> (first, second: A) { return 0, 0 }
b :: proc(x: ^bool) -> (first, second: A) { return 0, 0 }
f :: proc{a, b}
main :: proc() { f(nil) }
