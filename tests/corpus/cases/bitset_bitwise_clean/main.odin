package main
E :: enum { A, B }
S :: bit_set[E]
b: S
c: S
main :: proc() {
	_ = b | c;
	_ = b & c;
	_ = b ~ c;
	_ = b &~ c;
}
