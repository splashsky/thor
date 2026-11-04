package main

import intrinsics "base:intrinsics"

f :: proc(a, b: #simd[4]bool) {
	_ = intrinsics.simd_lanes_lt(a, b)
}

main :: proc() {}
