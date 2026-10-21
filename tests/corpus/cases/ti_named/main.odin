package main
S :: struct { x: int }
main :: proc() {
	t := type_info_of(T = S)
	_ = t
}
