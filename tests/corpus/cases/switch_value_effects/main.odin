package main

import "core:fmt"

mark :: proc(label: string, value: int) -> int {
	fmt.println(label, value)
	return value
}

main :: proc() {
	switch value := mark("init", 2); mark("value", value) {
	case:
		fmt.println("default")
	case mark("first", 1), mark("second", 2):
		fmt.println("match")
	case mark("third", 3):
		fmt.println("third")
	}
}
