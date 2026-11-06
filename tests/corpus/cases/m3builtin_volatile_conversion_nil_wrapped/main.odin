package main

import "base:intrinsics"

main :: proc() {
	i: (i32)
	(intrinsics.volatile_store)((&i), (nil))
	(intrinsics.volatile_store)((&i), (int))
}
