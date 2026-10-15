package main

import "core:fmt"

mark :: proc(label: string, value: int) -> int {
	fmt.println(label, value)
	return value
}

main :: proc() {
	for i := mark("init", 0); i < mark("limit", 3); i += mark("post", 1) {
		fmt.println("body", i)
		if i == 1 do continue
		if i == 2 do break
	}
}
