package main
A :: enum { X, Y }
B :: enum { P, Q }
main :: proc() {
	s: bit_set[A]
	t: bit_set[B]
	_ = s == t;
}
