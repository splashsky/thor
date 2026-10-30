package main
S :: struct{x: int}
main :: proc() {
s: S
y := s[0:1]
_ = y
}
