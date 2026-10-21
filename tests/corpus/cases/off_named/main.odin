package main
S :: struct { x: int }
main :: proc() {
	n := offset_of(T = S)
	_ = n
}
