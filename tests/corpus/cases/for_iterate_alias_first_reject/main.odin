package main
A :: S
S :: struct {x: int}
main :: proc() {
a := A{1}
for v in a {
_ = v
}
}
