package main

f :: proc "c" (n: int, #c_vararg rest: ..int) -> int {return n}
pair :: proc "contextless" () -> (int, int) {return 1, 2}

main :: proc() {
	n := int(7)
	assert(f(n, 1, 2) == 7)
	assert((f)((n), (1), (2)) == 7)
	assert(f(n, pair()) == 7)
}
