package main

import "base:intrinsics"

V :: (#simd[8]u32)

main :: proc() {
	a, b: (V)
	result: (#simd[4]u32) = (intrinsics.simd_shuffle)((a), (b), (0), (7), (8), (15))
	_ = result
}
