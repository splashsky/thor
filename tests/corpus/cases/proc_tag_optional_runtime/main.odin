package main

import "core:fmt"

calls: int

lookup :: proc(x: int) -> (int, bool) #optional_ok {
	calls += 1
	return x * 2, x > 0
}

main :: proc() {
	a := lookup(3)
	b, ok := lookup(-2)
	lookup(0)
	fmt.println(a, b, ok, calls)
}
