package main
D :: distinct bool
main :: proc() {
	u: union {D, bool}
	_ = u == true
}
