package main

import "base:runtime"

boolean :: (proc "contextless" () -> ((int), (bool)) #optional_ok {return (7), (true)})
boolean_forward :: (proc "contextless" () -> ((int), (bool)) #optional_ok {return ((boolean)())})
allocation :: (proc "contextless" () -> ((int), (runtime.Allocator_Error)) #optional_allocator_error {return (9), (.None)})
allocation_forward :: (proc "contextless" () -> ((int), (runtime.Allocator_Error)) #optional_allocator_error {return ((allocation)())})
main :: proc() {
	a, ok := ((boolean_forward)())
	b, err := ((allocation_forward)())
	assert((a == (7)) && (ok) && (b == (9)) && (err == (.None)))
}
