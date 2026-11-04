package main

import "base:runtime"

with_ok :: proc() -> (int, bool) #optional_ok {
	return 1, true
}

without_ok :: proc() -> (int, bool) {
	return 1, true
}

with_error :: proc() -> (int, runtime.Allocator_Error) #optional_allocator_error {
	return 1, .None
}

without_error :: proc() -> (int, runtime.Allocator_Error) {
	return 1, .None
}

Bool_Choice :: union {type_of(with_ok), type_of(without_ok)}
Error_Choice :: union {type_of(with_error), type_of(without_error)}

main :: proc() {}
