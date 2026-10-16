package main

import "core:fmt"

calls: int

sum :: proc(a, #no_alias b: int) -> int {
	calls += 1
	return a + b
}

main :: proc() {
	x := 5
	fmt.println(sum(x, x), calls)
}
