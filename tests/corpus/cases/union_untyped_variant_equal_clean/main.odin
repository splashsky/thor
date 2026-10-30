package main
U :: union {int, string}
main :: proc() {
	u: U
	_ = u == 1
	_ = "x" != u
}
