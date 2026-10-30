package main
E :: enum {One, Two}
U :: union {E, bool}
main :: proc() {
	u: U
	_ = 0.0 == u
}
