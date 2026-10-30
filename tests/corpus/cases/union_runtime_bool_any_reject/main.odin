package main
main :: proc() {
	u: union {any, int}
	x: bool
	_ = u == !x
}
