package main

import "core:fmt"

post :: proc(value: int) -> int {
	fmt.println("post", value)
	return value + 1
}

main :: proc() {
	for i := 0; i < 3; i = post(i) {
		defer fmt.println("leave", i)
		fmt.println("body", i)
		if i == 0 do continue
		if i == 1 do break
	}
	fmt.println("done")
}
