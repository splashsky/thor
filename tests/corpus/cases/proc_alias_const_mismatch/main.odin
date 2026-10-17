package main

apply :: proc(x: int) -> int {
	return x
}

X: int : apply

main :: proc() {
	_ = X
}
