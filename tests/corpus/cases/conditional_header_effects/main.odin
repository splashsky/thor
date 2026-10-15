package main

import "core:fmt"

mark :: proc(value: int) -> int {fmt.println("mark", value); return value}

main :: proc() {
	result := 0
	if chosen := mark(2); chosen < 0 {
		result = 1
	} else if mark(3) > 0 {
		result = chosen + 3
	} else {result = 4}
	fmt.println(result)
}
