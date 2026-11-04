package main

import intrinsics "base:intrinsics"

f :: proc(a, b: #simd[4]i16, x, y: #simd[4]bool) {
	p: #simd[4]u8 = intrinsics.simd_lanes_eq((x), (y))
	q: #simd[4]u16 = intrinsics.simd_lanes_lt((a), (b))
	r: #simd[4]u16 = intrinsics.simd_lanes_le((a), (b))
	s: #simd[4]u16 = intrinsics.simd_lanes_gt((a), (b))
	t: #simd[4]u16 = intrinsics.simd_lanes_ge((a), (b))
	_ = p
	_ = q
	_ = r
	_ = s
	_ = t
}

main :: proc() {}
