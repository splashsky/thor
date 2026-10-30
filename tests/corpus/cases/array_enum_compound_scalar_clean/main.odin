package main
E :: enum {A, B}
main :: proc() {
	a: [2]E
	b: E
	a += b
	a &= b
}
