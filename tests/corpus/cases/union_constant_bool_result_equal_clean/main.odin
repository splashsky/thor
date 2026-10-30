package main
D :: distinct bool
D8 :: distinct b8
main :: proc() {
	u: union {D, D8}
	_ = u == (1 == 1)
	_ = (1 == 1) == u
}
