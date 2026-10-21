package main
S :: struct { x: int }
T :: type_info_of(S)
main :: proc() {
	_ = T
}
