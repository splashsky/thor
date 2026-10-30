package main
main :: proc() {
	a: union {int, string}
	b: union {string, int}
	_ = a == b
}
