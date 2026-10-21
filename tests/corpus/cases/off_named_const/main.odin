package main
C :: 1
S :: struct { x: int }
main :: proc() {
	n := offset_of(C, x)
	_ = n
}
