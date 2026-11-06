package main

import "base:intrinsics"

main :: proc() {
	a, b: (#simd[4]u32)
	_ = (intrinsics.simd_shuffle)((a), (b), (8), (0))
}
