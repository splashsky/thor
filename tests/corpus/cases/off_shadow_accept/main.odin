package main
offset_of :: proc(x: int) -> int {
	return x
}
main :: proc() {
	n := offset_of(1)
	_ = n
}
