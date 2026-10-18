package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

S :: struct {
	x: int,
	y: bool,
}

main :: proc() {
	s := S{two(1)}
	_ = s
}
