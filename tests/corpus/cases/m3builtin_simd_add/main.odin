package main

import "base:intrinsics"
Add :: intrinsics.simd_add
Vector :: #simd[4]f32

add :: proc(a, b: Vector) -> Vector {
	return Add(a, b)
}

main :: proc() {}
