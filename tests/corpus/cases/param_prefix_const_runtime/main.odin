package main

import "core:fmt"

offset :: proc(#const n: int) -> int {
	return n + 2
}

main :: proc() {
	fmt.println(offset(3), offset(7))
}
