package main

mk :: proc(x: string) -> [3]int {
	_ = x
	return {1, 2, 3}
}

main :: proc() {
	y := mk(1)[9]
	_ = y
}
