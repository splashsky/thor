package main

import "core:fmt"

index :: proc(value: int) -> int {
	fmt.println("index", value)
	return value
}

value :: proc(number: int) -> int {
	fmt.println("value", number)
	return number
}

main :: proc() {
	items := [2]int{1, 2}
	items[index(0)], items[index(1)] = value(3), value(4)
	items[index(0)] += value(5)
	fmt.println(items[0], items[1])
}
