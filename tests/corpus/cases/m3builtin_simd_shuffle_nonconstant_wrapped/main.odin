package main

import "base:intrinsics"

main :: proc() {
	a, b: (#simd[4]u32)
	index := (0)
	_ = (intrinsics.simd_shuffle)((a), (b), (index), (0))
}
