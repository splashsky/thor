package main

apply :: proc(x: int) -> int {
	return x
}

main :: proc() {
	_ = apply(apply(1))
}
