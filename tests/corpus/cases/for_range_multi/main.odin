package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

main :: proc() {
	for i in 0..<two(1) {
		_ = i
	}
}
