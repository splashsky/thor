package main

main :: proc() {
	foo :: proc(x: int) -> int {
		return x
	}
	y := foo("s")
	_ = y
}
