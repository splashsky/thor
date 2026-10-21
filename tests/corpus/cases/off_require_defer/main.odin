package main
S :: struct { x: int }
main :: proc() {
	defer offset_of(S, x)
}
