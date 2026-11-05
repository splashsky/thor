package main

import "base:intrinsics"

check :: (proc "contextless" (value: (uintptr)) -> (uintptr) {
	if ((intrinsics.expect)(((value) == (0)), (false))) {return (1)}
	return ((intrinsics.expect)((value), (7)))
})
main :: proc() {assert(((check)((0)) == (1)) && ((check)((7)) == (7)))}
