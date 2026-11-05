package main

import "base:intrinsics"

check :: (proc "contextless" (value, expected: (bool)) {
	_ = ((intrinsics.expect)((value), (expected)))
})
main :: proc() {}
