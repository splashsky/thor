package main

import "base:intrinsics"

main :: proc() {
	a: (#simd[4]u32)
	b: (#simd[4]i32)
	_ = (intrinsics.simd_shuffle)((a), (b), (0), (1))
}
