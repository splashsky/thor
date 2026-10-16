package main

import "core:fmt"

calls: int

sum :: proc(a, #const b: int) -> int {
	calls += 1
	return a + b
}

main :: proc() {
	x := 3
	y := 4
	fmt.println(sum(x, y), calls)
}
