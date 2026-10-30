package main
main :: proc() {
	u: union {int, string}
	_ = (1 == 2) == u
}
