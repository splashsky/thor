package main
S :: struct {x: int}
main :: proc() {
	a: [2][2]S
	b: S
	_ = a == b
}
