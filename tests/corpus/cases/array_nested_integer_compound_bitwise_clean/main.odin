package main
main :: proc() {
	a: [2][2]int
	b: [2][2]int
	a &= b
	a |= b
	_ = a
}
