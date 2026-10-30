package main
U :: union {int, string}
main :: proc() {
	a: [2]U
	b: U
	_ = b < a
}
