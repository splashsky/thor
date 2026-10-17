package main

apply :: proc "c" (x: int) -> int {
	return x
}

q: int = apply

main :: proc() {
	_ = q
}
