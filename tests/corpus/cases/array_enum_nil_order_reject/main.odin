package main
E :: enum {A, B}
main :: proc() {
	a: [2]E
	_ = nil < a
}
