package main
E :: enum {A, B}
main :: proc() {
	a: [2]E
	b: E
	x := a + b
	y := b & a
	eq := a == b
	_, _, _ = x, y, eq
}
