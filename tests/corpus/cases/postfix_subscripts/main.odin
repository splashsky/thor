package main

import "core:fmt"

base :: proc() -> [3]int {
	fmt.println("base")
	return {10, 20, 30}
}

index :: proc() -> int {
	fmt.println("index")
	return 1
}

main :: proc() {
	values := [4]int{1, 2, 3, 4}
	grid := matrix[2, 2]int{1, 2, 3, 4}
	fmt.println(values[1], len(values[:]), len(values[1:]), len(values[:2]), len(values[1:3]), grid[1, 0])
	fmt.println(base()[index()])
}
