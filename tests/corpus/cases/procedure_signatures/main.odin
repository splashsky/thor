package main

import "core:fmt"

combine :: proc(first, second: int, scale: int = 2) -> (value: int, ok: bool) {
	return (first + second) * scale, true
}

main :: proc() {
	handler: proc(int, int, int) -> (int, bool) = combine
	a, a_ok := handler(2, 3, 4)
	b, b_ok := combine(1, 2)
	c, c_ok := combine(second = 5, first = 2, scale = 3)
	fmt.println(a, a_ok, b, b_ok, c, c_ok)
}
