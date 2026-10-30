package main
E :: enum {A, B}
main :: proc() {
	a: [2]E
	b: [2]E
	a &= b
}
