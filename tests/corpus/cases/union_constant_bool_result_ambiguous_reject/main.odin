package main
main :: proc() {
	u: union {b8, b16}
	_ = u == (1 == 1)
}
