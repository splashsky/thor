package main

apply :: proc(x: int) -> int {
	return x
}

F :: apply

main :: proc() {
	F(1)
}
