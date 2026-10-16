package main

import "core:fmt"

S :: struct {x: int}

sum :: proc(a, using b: S) -> int {
	return a.x + b.x
}

main :: proc() {
	fmt.println(sum(S{3}, S{4}))
}
