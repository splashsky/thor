package main

import intrinsics "base:intrinsics"

f :: proc(a, b: #simd[4]i32) {
	_ = intrinsics.simd_div(a, b)
}

main :: proc() {}
