package main

current := 3

f :: proc "contextless" (value: int = current) -> int {
	return value
}

g :: proc "contextless" (value: int = (current), rest: ..int) -> int {
	return value + len(rest)
}

main :: proc() {
	assert(f() == 3 && (f)() == 3)
	assert(g() == 3 && (g)() == 3)
	current = 7
	assert(f() == 7 && (g)() == 7)
}
