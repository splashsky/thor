package main

import "base:intrinsics"

main :: proc() {
	_ = (intrinsics.volatile_load)()
	(intrinsics.volatile_store)((42))
}
