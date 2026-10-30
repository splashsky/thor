package main
S :: struct{x: int}
f :: proc(s: S) -> S {
return s
}
main :: proc() {
s: S = {x = 1}
z := s.f().f()
_ = z
}
