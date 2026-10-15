package main

import "core:fmt"

total :: proc(base: int, values: ..int, scale: int = 1) -> int {
	result := base
	for value in values {result += value}
	return result * scale
}

main :: proc() {
	values := [2]int{2, 3}
	fmt.println(total(10, 1, 2, scale = 3), total(5), total(1, ..values[:], scale = 2))
}
