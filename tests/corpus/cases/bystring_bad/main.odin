package main
S :: struct { x: int }
main :: proc() {
	n := offset_of_by_string(S, "zzz")
	_ = n
}
