package main

import "base:intrinsics"

Copy :: intrinsics.mem_copy_non_overlapping

copy_raw :: proc(dst, src: rawptr, count: int) {
	Copy(dst, src, count)
}

copy_typed :: proc(dst: ^u32, src: [^]u32) {
	intrinsics.mem_copy(dst, src, 4)
}

main :: proc() {}
