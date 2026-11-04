package main

import intrinsics "base:intrinsics"

I :: distinct i32

f :: proc(a: #simd[4]I, b: #simd[4]f32) {
	p: I = intrinsics.simd_reduce_add_bisect((a))
	q: f32 = intrinsics.simd_reduce_mul_bisect((b))
	r: I = intrinsics.simd_reduce_add_ordered((a))
	s: f32 = intrinsics.simd_reduce_mul_ordered((b))
	t: I = intrinsics.simd_reduce_add_pairs((a))
	u: f32 = intrinsics.simd_reduce_mul_pairs((b))
	_ = p
	_ = q
	_ = r
	_ = s
	_ = t
	_ = u
}

main :: proc() {}
