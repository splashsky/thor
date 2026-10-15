package main

import "core:fmt"

identity :: proc(value: $T) -> T
where T == int || T == f64
{
	return value
}
scale :: proc($N: int, value: int) -> int where N > 0, N < 4 {
	return N * value
}

main :: proc() {
	fmt.println(identity(6), identity(1.25), scale(3, 4))
}
