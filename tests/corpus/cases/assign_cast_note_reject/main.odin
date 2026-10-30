package main
S :: struct{x: int}
main :: proc() {
a: struct{x: int} = {x = 1}
s: S = a
_, _ = a, s
}
