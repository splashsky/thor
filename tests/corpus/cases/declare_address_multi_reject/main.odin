package main
S :: struct{x: int}
main :: proc() {
s: S
p, q: ^S = s, s
_ = p; _ = q
}
