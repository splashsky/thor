package main
S :: struct{x: int}
main :: proc() {
a: []S
p: ^S = a[0]
_ = p
}
