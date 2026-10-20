package main
S :: struct{x: int}
main :: proc() {
	a, b: S = {}, {}
	_ = a < b
}
