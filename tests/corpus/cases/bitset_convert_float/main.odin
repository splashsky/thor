package main
E :: enum { A, B, C }
S :: bit_set[E]
b: S
main :: proc() {
	_ = b == 1.5
}
