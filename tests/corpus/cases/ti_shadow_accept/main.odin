package main
type_info_of :: proc(x: int) -> int {
	return x
}
main :: proc() {
	n := type_info_of(1)
	_ = n
}
