package main

import "base:runtime"

Other_Error :: distinct runtime.Allocator_Error

problem :: proc() -> (value: int, err: Other_Error) #optional_allocator_error {
	return
}

main :: proc() {}
