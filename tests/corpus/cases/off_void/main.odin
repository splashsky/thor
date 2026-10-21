package main
foo :: proc() {}
S :: struct { x: int }
main :: proc() {
	n := offset_of(foo(), x)
	_ = n
}
