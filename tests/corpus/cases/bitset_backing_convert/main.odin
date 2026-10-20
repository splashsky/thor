package main
E :: enum { A, B }
S :: bit_set[E; u16]
b: S
main :: proc() {
	_ = b == 1;
}
