package main
S :: struct { x: int }
main :: proc() {
	s: S
	n := offset_of(s, x)
	_ = n
	_ = s
}
