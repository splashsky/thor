package main

apply :: proc(x: int) -> (int, bool) {
	return x, true
}

x: int = apply

main :: proc() {
	_ = x
}
