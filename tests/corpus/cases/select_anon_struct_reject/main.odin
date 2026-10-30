package main
main :: proc() {
s: struct{x: int}
y := s.y
_ = y
}
