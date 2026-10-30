package main
E :: enum {A, B}
main :: proc() {
	a: [2]E
	_ = a == nil
	_ = nil != a
}
