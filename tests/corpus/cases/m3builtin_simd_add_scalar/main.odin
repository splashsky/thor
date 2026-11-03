package main

import "base:intrinsics"
Add :: intrinsics.simd_add

bad :: proc(v: #simd[4]f32, x: f32) {
	_ = Add(v, x)
}

main :: proc() {
	_ = Add(1, 2)
}
