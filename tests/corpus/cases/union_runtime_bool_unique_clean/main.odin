package main
main :: proc() {
	u: union {bool, int}
	x: bool
	_ = u == !x
	_ = !x == u
}
