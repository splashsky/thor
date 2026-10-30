package main
main :: proc() {
	u: union {int, string}
	x: bool
	_ = u == !x
}
