package main
A :: int
a :: proc(x, y: (^ /* comment */ A)) {}
b :: proc(x, y: ^bool) {}
f :: proc{a, b}
main :: proc() { f(nil, nil) }
