package main
S :: struct{x: int}
s :: proc() -> []S {return nil}
main :: proc() {
p: ^S = s()[0]
_ = p
}
