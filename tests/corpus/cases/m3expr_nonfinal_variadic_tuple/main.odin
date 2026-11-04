package main

f :: proc(a: int, values: ..int, tail: int = 10) -> int {
	result := a + tail
	for value in values { result += value }
	return result
}

pair :: proc() -> (int, int) { return 1, 2 }

main :: proc() {
	assert(f(pair()) == 13)
	assert((f)((pair)()) == 13)
}
