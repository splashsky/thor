package main
main :: proc() {
	a: [2]bool
	b: [2]bool
	a &= b
	a |= b
	_ = a
}
