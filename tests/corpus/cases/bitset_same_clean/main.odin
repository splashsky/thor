package main
E :: enum { A, B }
S :: bit_set[E]
b: S
d: S
main :: proc() {
	_ = b == d
}
