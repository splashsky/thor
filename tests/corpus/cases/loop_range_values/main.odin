package main

import "core:fmt"

bound :: proc(label: string, value: int) -> int {
	fmt.println(label)
	return value
}

main :: proc() {
	for i in bound("start", 1)..<bound("end", 3) {
		fmt.println("half", i)
	}
	for i in 1..=3 {
		fmt.println("full", i)
	}
	for offset := 10; value, index in ([]int{3, 4}) {
		fmt.println(offset + value, index)
	}
}
