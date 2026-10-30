package main
U :: union {int, string}
V :: union {int, string}
main :: proc() {
	a: U
	b: V
	_ = a == b
}
