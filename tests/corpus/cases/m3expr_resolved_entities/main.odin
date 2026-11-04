package main

import "dep"

value: int = 41
increment :: proc(x: int) -> int { return x + 1 }

main :: proc() {
	a := increment(value)
	b := dep.increment(dep.value)
	assert(a == 42 && b == 42)
}
