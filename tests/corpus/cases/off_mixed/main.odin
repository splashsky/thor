package main
S :: struct { x: int }
main :: proc() {
	n := offset_of(S, F = x)
	_ = n
}
