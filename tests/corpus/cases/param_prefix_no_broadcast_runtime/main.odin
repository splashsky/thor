package main

import "core:fmt"

sum :: proc(#no_broadcast values: [3]int) -> int {
	return values[0] + values[1] + values[2]
}

main :: proc() {
	fmt.println(sum([3]int{2, 3, 4}))
}
