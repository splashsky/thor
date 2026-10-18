package main

pair :: proc(x: int) -> (int, int) {
	return x, x
}

main :: proc() {
	for v in pair(1) {
		_ = v
	}
}
