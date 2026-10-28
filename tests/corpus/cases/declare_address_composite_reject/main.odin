package main
S :: struct{x: int}
main :: proc() {
p: ^S = S{}
_ = p
}
