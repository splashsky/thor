package main

apply :: proc(x: int = 7) -> int {
	return x
}

main :: proc() {
	_ = apply()
}
