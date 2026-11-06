package main

import "base:intrinsics"

V :: (#simd[4]u32)

main :: proc() {
	a, b: (V)
	_ = (intrinsics.simd_shuffle)((a), (b), (0), (1), (2))
}
