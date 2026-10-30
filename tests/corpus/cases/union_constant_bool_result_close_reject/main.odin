package main
main :: proc() {
	u: union {int, string}
	_ = u == (1 == 2)
}
