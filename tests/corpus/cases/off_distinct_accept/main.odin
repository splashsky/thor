package main
D :: distinct struct { x: int, y: int }
main :: proc() {
	n: uintptr = offset_of(D, y)
	_ = n
}
