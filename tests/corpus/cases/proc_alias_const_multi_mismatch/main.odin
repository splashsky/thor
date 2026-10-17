package main

apply :: proc(x: int) -> (int, bool) {
	return x, true
}

X: int : apply

main :: proc() {
	_ = X
}
