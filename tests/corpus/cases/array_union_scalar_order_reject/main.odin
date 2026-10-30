package main
U :: union {int, string}
main :: proc() {
	a: [2][3]U
	b: U
	_ = a < b
}
