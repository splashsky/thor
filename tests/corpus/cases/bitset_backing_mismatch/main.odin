package main
E :: enum { A, B }
S :: bit_set[E; u8]
T :: bit_set[E; u16]
b: S
t: T
main :: proc() {
	_ = b == t;
}
