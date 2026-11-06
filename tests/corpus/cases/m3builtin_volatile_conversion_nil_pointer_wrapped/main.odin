package main

import "base:intrinsics"

main :: proc() {
	p: (^int)
	(intrinsics.volatile_store)((&p), (nil))
}
