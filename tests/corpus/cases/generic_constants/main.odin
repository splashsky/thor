package main

import "core:fmt"

scale :: proc($N: int, value: int) -> int {return N * value}
add :: proc($N, $M: int) -> int {return N + M}

value :: proc() -> int {
	fmt.println("value")
	return 3
}

main :: proc() {
	fmt.println(scale(2, value()), add(4, 5))
}
