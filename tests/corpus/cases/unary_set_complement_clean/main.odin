package main
A :: enum { X, Y }
main :: proc() {
	s: bit_set[A]
	_ = ~s;
}
