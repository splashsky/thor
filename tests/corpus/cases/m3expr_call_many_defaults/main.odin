package main

add :: proc(a: int, b: int = 1) -> int { return a + b }

main :: proc() {
	_ = add(1, 2, 3)
}
