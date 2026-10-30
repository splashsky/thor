package main
main :: proc() {
	u: union {b8, bool}
	_ = u < true
}
