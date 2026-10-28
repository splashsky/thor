package main
S :: struct{x: int}
main :: proc() {
s: struct {x: S}
p: ^S = s.x
_ = p
}
