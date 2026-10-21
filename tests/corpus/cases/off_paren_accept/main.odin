package main
S :: struct { x: int }
main :: proc() {
	s: S
	a: uintptr = offset_of((S), (x))
	b: uintptr = offset_of((s.x))
	_ = a
	_ = b
	_ = s
}
