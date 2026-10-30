package main
D :: distinct bool
D8 :: distinct b8
main :: proc() {
	u: union {D8, D}
	_ = u < true
}
