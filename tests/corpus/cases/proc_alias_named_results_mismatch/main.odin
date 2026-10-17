package main

apply :: proc(x: int) -> (a: int, b: bool) {
	return x, true
}

q: int = apply

main :: proc() {
	_ = q
}
