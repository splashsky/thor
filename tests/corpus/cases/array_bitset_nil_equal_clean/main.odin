package main
E :: enum {A, B}
B :: bit_set[E]
main :: proc() {
	a: [2]B
	_ = a == nil
	_ = nil != a
}
