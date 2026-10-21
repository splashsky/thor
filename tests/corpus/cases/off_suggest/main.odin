package main
S :: struct { x: int, xyz: int }
main :: proc() {
	n := offset_of(S, xy)
	_ = n
}
