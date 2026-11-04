package p

unnamed :: proc() -> (int, bool) {
	return 1
}

named :: proc(x: int) -> (a: int, b: bool) {
	return x
}

bare :: proc() -> (a: int, b: bool) {
	return
}

main :: proc() {}
