package main
S :: struct { x: int }
main :: proc() {
	q := "x"
	n := offset_of_by_string(S, q)
	_ = n
	_ = q
}
