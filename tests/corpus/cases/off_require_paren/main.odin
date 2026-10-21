package main
S :: struct { x: int }
main :: proc() {
	(offset_of(S, x))
}
