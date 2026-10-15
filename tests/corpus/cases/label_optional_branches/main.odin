package main

import "core:fmt"

read :: proc(value: int) -> (int, bool) {
	fmt.println("read", value)
	return value, value < 2
}

main :: proc() {
	scan: for i := 0; i < 4; i += 1 {
		value := read(i) or_break scan
		fmt.println(value)
	}
	skip: for i := 0; i < 3; i += 1 {
		value := read(i) or_continue skip
		fmt.println("keep", value)
	}
}
