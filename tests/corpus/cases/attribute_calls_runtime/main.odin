package main

import "core:fmt"

calls: int

main :: proc() {
	@require_results
	@(cold)
	f :: proc(x: int) -> int {
		calls += 1
		return x + 2
	}
	a := f(3)
	fmt.println(a, calls)
}
