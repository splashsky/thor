package main
S :: struct { x: int }
main :: proc() {
	offset_of_by_string(S, "x")
}
