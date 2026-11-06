package main

import "base:intrinsics"

main :: proc() {
	f: (f32)
	(intrinsics.volatile_store)((&f), (1e100))
	(intrinsics.volatile_store)((&f), (1.1e100))
}
