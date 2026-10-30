package main
D :: distinct bool
D8 :: distinct b8
main :: proc() {
	u: union {D, D8}
	x: bool
	_ = !x == u
}
