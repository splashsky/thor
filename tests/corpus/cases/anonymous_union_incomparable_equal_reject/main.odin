package main
main :: proc() {
	a: union {[]int, int}
	b: union {[]int, int}
	_ = a == b
}
