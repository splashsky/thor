package main
U :: union {int, string}
main :: proc() {
	a: U
	b: union {int, string}
	_ = a == b
}
