package main
main :: proc() {
	u: union {string, cstring}
	_ = u < "x"
}
