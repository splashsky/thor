package main

import "core:fmt"

pair :: proc() -> (a, #const b: int) {
	return 1, 2
}

main :: proc() {
	a, b := pair()
	fmt.println(a, b)
}
