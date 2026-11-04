package main

f :: proc(a: int, values: ..int, tail: int = 10) -> int {
	result := a + tail
	for value in values { result += value }
	return result
}

main :: proc() {
	assert(f(1) == 11)
	assert(f(1, 2, 3) == 16)
	assert((f)(1, 2) == 13)
}
