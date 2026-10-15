package main

import "core:fmt"

values :: proc(items: []int) -> []int {
	fmt.println("values")
	return items
}

main :: proc() {
	items := [2]int{3, 4}
	for value, index in values(items[:]) {
		fmt.println(value, index)
	}
	items = [2]int{1, 2}
	for &value, index in items {
		value += index + 10
	}
	fmt.println(items[0], items[1])
}
