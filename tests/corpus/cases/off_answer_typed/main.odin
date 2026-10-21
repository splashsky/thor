package main
S :: struct { x: int, y: int }
main :: proc() {
	x: string = offset_of(S, y)
	_ = x
}
