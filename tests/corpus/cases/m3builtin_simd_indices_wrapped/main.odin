package main

import intrinsics "base:intrinsics"

V :: #simd[4]i32

f :: proc() {
	a: V = intrinsics.simd_indices((V))
	b: #simd[4]f32 = intrinsics.simd_indices((#simd[4]f32))
	_ = a
	_ = b
}

main :: proc() {}
