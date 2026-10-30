package main

v :: proc(x: int) {
	_ = x
}

main :: proc() {
	y := -v()
	_ = y
}
