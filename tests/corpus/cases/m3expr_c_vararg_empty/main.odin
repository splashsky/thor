package main

f :: proc "c" (n: int, #c_vararg items: ..int) -> int {return n}
g :: proc "c" (#c_vararg items: ..int) -> int {return 7}

main :: proc() {
	n := int(42)
	assert(f(n) == n)
	assert((f)((n)) == n)
	assert(g() == 7)
	assert((g)() == 7)
}
