package main
main :: proc() {
	id := typeid_of(S)
	t := type_info_of(id)
	_ = t
	_ = id
}
S :: struct { x: int }
