package main
S :: struct { x: int }
main :: proc() {
	s: string = type_info_of(S)
	_ = s
}
