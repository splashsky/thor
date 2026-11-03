package main
A :: enum {Missing, Common}
B :: enum {Other, Common}
U :: union {A, B, int}
main :: proc() {
	a: U = .Missing
	b: U = .Other
	_ = a
	_ = b
}
