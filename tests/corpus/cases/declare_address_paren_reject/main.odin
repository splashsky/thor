package main
S :: struct{x: int}
main :: proc() {
s: S
p: ^S = (s)
_ = p
}
