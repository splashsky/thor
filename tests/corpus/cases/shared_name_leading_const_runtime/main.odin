package main

import "core:fmt"

sum :: proc(#const a, b: int) -> int {
	return a + b
}

main :: proc() {
	fmt.println(sum(3, 4))
}
