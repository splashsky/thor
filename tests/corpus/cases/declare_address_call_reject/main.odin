package main
S :: struct{x: int}
main :: proc() {
s :: proc() -> S { return {} }
x: ^S = s()
_ = x
}
