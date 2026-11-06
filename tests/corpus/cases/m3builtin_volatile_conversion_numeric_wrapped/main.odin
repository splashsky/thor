package main

import "base:intrinsics"

Bad :: 300

main :: proc() {
	small: (u8)
	i: (i32)
	(intrinsics.volatile_store)((&small), (Bad))
	(intrinsics.volatile_store)((&i), (1.5))
}
