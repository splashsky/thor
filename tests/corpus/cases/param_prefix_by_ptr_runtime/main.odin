package main

import "core:fmt"

S :: struct {x, y: int}
calls: int

read :: proc(#by_ptr value: S) -> int {
	calls += 1
	return value.x + value.y
}

main :: proc() {
	s := S{3, 4}
	fmt.println(read(s), s.x, s.y, calls)
}
