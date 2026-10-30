package main
S :: struct{x: int}
main :: proc() {
s: S
p := &s
pp := &p
y := pp.x
_ = y
}
