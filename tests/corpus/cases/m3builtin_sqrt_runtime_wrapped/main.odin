package main

import intrinsics "base:intrinsics"

F :: distinct f32

f :: proc(a: F, b: #simd[4]f64, c: #simd[4]F) {
	x: F = intrinsics.sqrt((a))
	y: #simd[4]f64 = intrinsics.sqrt((b))
	z: #simd[4]F = intrinsics.sqrt((c))
	_ = x
	_ = y
	_ = z
}

main :: proc() {}
