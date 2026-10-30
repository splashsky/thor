package main
S :: struct {xs: []int}
main :: proc() {
	a: [2]S
	b: S
	_ = b == a
}
