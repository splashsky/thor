package main

f :: proc "contextless" (n: int = 2 + 3) -> int {return n}
main :: proc() {
	assert(f() == 5)
	assert((f)() == 5)
	assert(f(9) == 9)
	assert((f)((9)) == 9)
}
