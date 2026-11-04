package main

import intrinsics "base:intrinsics"

f :: proc(a, b: #simd[1]f32) {
	_ = intrinsics.simd_pairwise_add(a, b)
}

main :: proc() {}
