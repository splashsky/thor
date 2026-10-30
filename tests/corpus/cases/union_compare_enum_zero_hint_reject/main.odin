package main
E :: enum {One, Two}
U :: union {E, string}
main :: proc() {
	u: U
	_ = u == 0
}
