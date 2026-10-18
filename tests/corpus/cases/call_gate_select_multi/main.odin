package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

main :: proc() {
	_ = two(1).x
}
