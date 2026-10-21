package main
S :: struct { x: int, y: int }
F :: "y"
N :: offset_of_by_string(S, F)
main :: proc() {
	a: [N]int
	b: [8]int
	a = b
}
