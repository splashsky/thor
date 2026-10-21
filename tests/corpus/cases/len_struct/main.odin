package main
S :: struct { a: int }
main :: proc() {
	s: S
	x := len(s)
	_ = x
	_ = s
}
