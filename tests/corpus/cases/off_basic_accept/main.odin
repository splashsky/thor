package main
S :: struct { x: int, y: int }
main :: proc() {
	n: uintptr = offset_of(S, y)
	_ = n
}
