package main
S :: struct {xs: []int}
main :: proc() {
	a: S
	b: S
	_ = a == b
}
