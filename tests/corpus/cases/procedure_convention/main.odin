package main

import "core:fmt"

increment :: proc "c\x64ecl" (value: int) -> int {
	return value + 1
}

main :: proc() {
	handler: proc "c" (int) -> int = increment
	fmt.println(handler(4))
}
