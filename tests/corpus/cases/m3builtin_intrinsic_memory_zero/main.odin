package main

import "base:intrinsics"

Zero :: intrinsics.mem_zero

clear :: proc(p: rawptr, n: int) {
	Zero(p, n)
}

clear_typed :: proc(p: ^u32) {
	intrinsics.mem_zero(p, 4)
}

main :: proc() {}
