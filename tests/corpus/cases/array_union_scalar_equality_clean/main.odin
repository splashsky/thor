package main
U :: union {int, string}
main :: proc() {
	a: [2]U
	b: U
	_ = a == b
	_ = b != a
}
