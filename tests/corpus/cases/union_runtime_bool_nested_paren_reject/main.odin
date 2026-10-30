package main
main :: proc() {
	u: union {bool, b8}
	x: bool
	_ = u == ((!x))
}
