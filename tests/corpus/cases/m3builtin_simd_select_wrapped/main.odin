package main

import intrinsics "base:intrinsics"

f :: proc(mask: #simd[4]i8, a, b: #simd[4]f64) {
	value: #simd[4]f64 = intrinsics.simd_select((mask), (a), (b))
	_ = value
}

main :: proc() {}
