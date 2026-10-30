package main
main :: proc() {
	u: union {i8, u8}
	_ = u < 300
}
