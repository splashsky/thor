package main

import "core:fmt"

main :: proc() {
	@(require_results, cold)
	identity :: proc(x: $T) -> T {
		return x
	}
	fmt.println(identity(9))
}
