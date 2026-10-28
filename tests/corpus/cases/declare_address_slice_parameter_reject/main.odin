package main
S :: struct{x: int}
p :: proc(a: []S) { x: ^S = a[0]; _ = x }
main :: proc() {}
