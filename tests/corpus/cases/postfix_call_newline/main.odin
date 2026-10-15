package main

combine :: proc(a, b: int) -> int {return a + b}

main :: proc() {
	_ = combine(1
		2)
}
