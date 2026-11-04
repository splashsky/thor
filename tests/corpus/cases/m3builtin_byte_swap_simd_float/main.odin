package main

import "base:intrinsics"

f :: proc(x: #simd[4]f32) {
	_ = intrinsics.byte_swap((x))
}

main :: proc() {}
