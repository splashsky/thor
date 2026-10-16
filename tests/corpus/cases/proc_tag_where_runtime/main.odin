package main

import "core:fmt"

identity :: proc(x: $T) -> T where T == int #bounds_check {
	return x
}

main :: proc() {
	fmt.println(identity(9))
}
