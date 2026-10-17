package main

apply :: proc(x: int, y: int) -> int {
	return x
}

main :: proc() {
	_ = apply("s")
}
