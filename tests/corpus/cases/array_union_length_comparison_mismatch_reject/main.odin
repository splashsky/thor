package main
U :: union {[]int, int}
main :: proc() {
	a: [2]U
	b: [3]U
	_ = a == b
}
