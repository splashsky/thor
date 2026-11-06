package main

import "base:intrinsics"

main :: proc() {
	value := i64(42)
	loaded := (intrinsics.volatile_load)((&value))
	(intrinsics.volatile_store)((&value), (loaded))
}
