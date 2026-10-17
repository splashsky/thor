package main

apply :: proc(x: int) -> int {
	return x
}

q: int = apply

main :: proc() {
	_ = q
}
