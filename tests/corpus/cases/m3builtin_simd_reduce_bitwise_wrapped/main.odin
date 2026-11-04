package main

import intrinsics "base:intrinsics"

I :: distinct u16

f :: proc(a: #simd[4]I, b: #simd[4]bool) {
	x: I = intrinsics.simd_reduce_and((a))
	y: bool = intrinsics.simd_reduce_xor((b))
	_ = x
	_ = y
}

main :: proc() {}
