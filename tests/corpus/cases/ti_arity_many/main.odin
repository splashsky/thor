package main
S :: struct { x: int }
main :: proc() {
	t := type_info_of(S, S)
	_ = t
}
