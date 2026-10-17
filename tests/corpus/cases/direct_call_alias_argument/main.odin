package main

apply :: proc(x: int) -> int {
	return x
}

F :: apply

main :: proc() {
	_ = F("s")
}
