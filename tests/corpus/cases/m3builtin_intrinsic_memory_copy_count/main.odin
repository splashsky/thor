package main

import "base:intrinsics"

copy :: proc(p: rawptr) {
	intrinsics.mem_copy(p, p, true)
}

main :: proc() {}
