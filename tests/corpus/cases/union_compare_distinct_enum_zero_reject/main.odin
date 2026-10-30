package main
E :: enum {One, Two}
D :: distinct E
U :: union {D, bool}
main :: proc() {
	u: U
	_ = u == 0
}
