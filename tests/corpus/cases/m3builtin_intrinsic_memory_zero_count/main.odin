package main

import "base:intrinsics"

clear :: proc(p: rawptr) {
	intrinsics.mem_zero(p, true)
}

main :: proc() {}
