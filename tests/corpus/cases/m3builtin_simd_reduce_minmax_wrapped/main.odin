package main

import intrinsics "base:intrinsics"

I :: distinct i32

f :: proc(a: #simd[4]I, b: #simd[4]f32) {
	low: I = intrinsics.simd_reduce_min((a))
	high: f32 = intrinsics.simd_reduce_max((b))
	_ = low
	_ = high
}

main :: proc() {}
