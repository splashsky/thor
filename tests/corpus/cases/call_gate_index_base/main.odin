package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

nores :: proc(x: int) {
}

main :: proc() {
	_ = nores(1)[two(2)]
}
