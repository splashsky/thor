package main

import "base:intrinsics"

main :: proc() {
	intrinsics.mem_copy_non_overlapping(7, 7, 1)
}
