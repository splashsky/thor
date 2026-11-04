package main

import "base:intrinsics"

f :: proc(x: #simd[4]f32) {
	_ = intrinsics.reverse_bits((x))
}

main :: proc() {}
