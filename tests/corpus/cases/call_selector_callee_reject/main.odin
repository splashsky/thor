package main
S :: struct{x: int}
main :: proc() {
s: S = {x = 1}
z := s.f()
_ = z
}
