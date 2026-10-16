package main

import "core:fmt"
import "base:runtime"

calls: int

allocate :: proc() -> (int, runtime.Allocator_Error) #optional_allocator_error {
	calls += 1
	return 7, .None
}

main :: proc() {
	a := allocate()
	b, err := allocate()
	fmt.println(a, b, err == .None, calls)
}
