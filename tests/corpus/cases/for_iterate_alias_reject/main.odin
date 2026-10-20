package main
S :: struct {x: int}
A :: S
main :: proc() {
a := A{1}
for v in a {
_ = v
}
}
