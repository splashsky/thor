package main

apply :: proc(x: int) -> int {
	return x
}

main :: proc() {
	_ = apply(1, x = 2)
}
