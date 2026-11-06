package main

import "base:intrinsics"

main :: proc() {
	i: (i64)
	(intrinsics.volatile_store)((&i), (true))
	(intrinsics.volatile_store)((&i), (false))
}
