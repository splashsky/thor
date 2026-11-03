package main

import "base:intrinsics"

main :: proc() {
	intrinsics.unaligned_store(1, 2)
}
