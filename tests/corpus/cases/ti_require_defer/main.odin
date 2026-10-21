package main
S :: struct { x: int }
main :: proc() {
	defer type_info_of(S)
}
