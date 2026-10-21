package main
S :: struct { x: int, y: int }
main :: proc() {
	n := offset_of(S, zzz)
	_ = n
}
