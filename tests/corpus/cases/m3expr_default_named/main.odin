package main

f :: proc "contextless" (n: int = 5, b: int) -> int {return n + b}

main :: proc() {
	assert(f(b = 2) == 7)
	assert((f)(b = (2)) == 7)
	assert(f(3, 2) == 5)
	assert((f)((3), (2)) == 5)
}
