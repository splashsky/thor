package main
main :: proc() {
	a: [2]bool
	b: bool
	a &= true
	a |= b
	a &= (1 == 1)
	_ = a
}
