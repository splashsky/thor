package main

import "core:fmt"

calls: int

value :: proc() -> int {
	calls += 1
	return calls
}

main :: proc() {
	@() a := value()
	@() @() b := value()
	fmt.println(a, b, calls)
}
