package main

import "base:intrinsics"

main :: proc() {
	_ = (intrinsics.volatile_load)((42))
	(intrinsics.volatile_store)((42), (0))
}
