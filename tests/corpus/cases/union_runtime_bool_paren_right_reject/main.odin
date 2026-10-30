package main
main :: proc() {
	u: union {bool, b8}
	x: int
	_ = u == (x == 1)
}
