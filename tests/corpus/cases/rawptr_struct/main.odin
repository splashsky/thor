package main
main :: proc() {
S :: struct {p:rawptr}
s:S
_ = s.p
}
