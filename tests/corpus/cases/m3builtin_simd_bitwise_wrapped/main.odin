package main

import intrinsics "base:intrinsics"

I :: distinct u16

f :: proc(a, b: #simd[4]I, x, y: #simd[4]bool) {
	p: #simd[4]I = intrinsics.simd_bit_and((a), (b))
	q: #simd[4]bool = intrinsics.simd_bit_or((x), (y))
	r: #simd[4]I = intrinsics.simd_bit_and_not((a), (b))
	_ = p
	_ = q
	_ = r
}

main :: proc() {}
