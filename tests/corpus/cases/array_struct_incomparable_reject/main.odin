package main
S :: struct {xs: []int}
main :: proc() {
	a: [2]S
	b: [2]S
	_ = a == b
}
