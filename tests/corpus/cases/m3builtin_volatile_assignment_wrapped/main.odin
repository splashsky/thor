package main

import "base:intrinsics"

main :: proc() {
	value := i64(0)
	(intrinsics.volatile_store)((&value), ("wrong"))
}
