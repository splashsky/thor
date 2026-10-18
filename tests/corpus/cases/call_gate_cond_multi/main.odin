package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

main :: proc() {
	if two(1) {
	}
}
