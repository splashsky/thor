package main
S :: struct{x: int}
main :: proc() {
p :: proc(s: S) { x: ^S = s; _ = x }
_ = p
}
