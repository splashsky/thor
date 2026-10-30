package main
S :: struct{x: int}
main :: proc() {
s: S
y := s.y
_ = y
}
