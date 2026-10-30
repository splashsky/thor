package main
main :: proc() {
	u: union {bool, b8}
	x: int
	_ = (x == 1) == u
}
