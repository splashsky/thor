package main

take :: proc(x, y: int) -> int {
	_, _ = x, y
	return x
}

main :: proc() {
	y := -take(1)
	_ = y
}
