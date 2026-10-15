package main

import "core:fmt"

pair :: proc() -> (int, int) {
	return 2, 3,
}

main :: proc() {
	x, y := pair()
	{x: int = 7; fmt.println("inner", x)} x, y = y, x
	first, second: int: 4, 5
	fmt.println("outer", x, y, first, second)
}
