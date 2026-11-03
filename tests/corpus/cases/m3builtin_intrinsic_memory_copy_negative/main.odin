package main

import "base:intrinsics"

copy :: proc(p: rawptr) {
	intrinsics.mem_copy_non_overlapping(p, p, -1)
}

main :: proc() {}
