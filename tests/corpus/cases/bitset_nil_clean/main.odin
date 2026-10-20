package main
E :: enum { A, B }
S :: bit_set[E]
b: S
main :: proc() {
	_ = b == nil
}
