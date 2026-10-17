package main

apply :: proc(x: int) -> int {
	return x
}

F: proc(int) -> int : apply

main :: proc() {
	_ = F
}
