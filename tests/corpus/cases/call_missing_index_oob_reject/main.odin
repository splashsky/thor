package main

mk :: proc(x: int) -> [3]int {
	_ = x
	return {1, 2, 3}
}

main :: proc() {
	y := mk()[9]
	_ = y
}
