package main

f :: proc(a: int, values: ..int, tail: int = 10) -> int {
	result := a + tail
	for value in values { result += value }
	return result
}

main :: proc() {
	values := []int{2, 3}
	assert(f(1, tail = 4) == 5)
	assert(f(1, 2, 3, tail = 4) == 10)
	assert(f(a = 1, values = values, tail = 4) == 10)
	assert(f(1, ..values, tail = 4) == 10)
}
