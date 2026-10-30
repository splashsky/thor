package main
main :: proc() {
	a: struct {xs: ^[]int}
	b: struct {xs: ^[]int}
	_ = a < b
}
