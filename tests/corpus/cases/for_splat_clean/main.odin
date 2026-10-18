package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

main :: proc() {
	for v in two(1) {
		_ = v
	}
}
