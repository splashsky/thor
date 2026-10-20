package main
E :: enum { A, B }
F :: enum { X, Y }
S :: bit_set[E]
T :: bit_set[F]
b: S
t: T
main :: proc() {
	_ = b == t
}
