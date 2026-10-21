package main
S :: struct { x: int }
P :: ^S
main :: proc() {
	n := offset_of(P, x)
	_ = n
}
