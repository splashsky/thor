package main
S :: struct{x: int}
main :: proc() {
s: S
p: ^int = s
_ = p
}
