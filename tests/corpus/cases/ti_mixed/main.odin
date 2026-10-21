package main
S :: struct { x: int }
main :: proc() {
	s: S
	t := type_info_of(s, T = S)
	_ = t
	_ = s
}
