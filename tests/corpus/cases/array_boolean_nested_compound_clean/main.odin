package main
main :: proc() {
	a: [2][2]bool
	b: [2][2]bool
	a |= b
	_ = a
}
