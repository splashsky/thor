package main
S :: struct { x: int, y: int }
main :: proc() {
	s: S
	n: uintptr = offset_of(s.y)
	_ = n
	_ = s
}
