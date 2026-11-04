package main

import intrinsics "base:intrinsics"

f :: proc(a, b: #simd[4]i32, x, y: #simd[4]f32) {
	p: #simd[4]i32 = intrinsics.simd_sub((a), (b))
	q: #simd[4]f32 = intrinsics.simd_mul((x), (y))
	r: #simd[4]f32 = intrinsics.simd_div((x), (y))
	s: #simd[4]i32 = intrinsics.simd_min((a), (b))
	t: #simd[4]f32 = intrinsics.simd_max((x), (y))
	u: #simd[4]i32 = intrinsics.simd_pairwise_add((a), (b))
	v: #simd[4]f32 = intrinsics.simd_pairwise_sub((x), (y))
	_ = p
	_ = q
	_ = r
	_ = s
	_ = t
	_ = u
	_ = v
}

main :: proc() {}
