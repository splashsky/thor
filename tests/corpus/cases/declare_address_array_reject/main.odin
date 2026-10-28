package main
S :: struct{x: int}
main :: proc() {
a: [2]S
p: ^S = a[0]
_ = p
}
