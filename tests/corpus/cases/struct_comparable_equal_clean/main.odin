package main
S :: struct {p: ^[]int}
main :: proc() {
	a: S
	b: S
	_ = a == b
}
