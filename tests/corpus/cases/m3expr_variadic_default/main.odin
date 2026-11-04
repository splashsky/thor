package main

f :: proc "contextless" (n: int = 5, items: ..int) -> int {
	return n + len(items)
}

main :: proc() {
	values := []int{1, 2}
	assert(f() == 5)
	assert((f)() == 5)
	assert(f(items = values) == 7)
	assert((f)(items = (values)) == 7)
	assert(f(7, 8, 9) == 9)
	assert((f)((7), (8), (9)) == 9)
}
