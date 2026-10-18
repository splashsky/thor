package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

main :: proc() {
	_ = 1 + two(1)
}
