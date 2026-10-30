package main
main :: proc() {
	a: union {int, string}
	b: union {int, string}
	_ = a == b
}
