package main

import "base:intrinsics"

V :: #simd[4]u8
Wide :: #simd[4]u32
Mask :: #simd[4]bool

byte_vector :: proc(x: V) -> V {
	return intrinsics.byte_swap(x)
}

wide_vector :: proc(x: Wide) -> Wide {
	return intrinsics.byte_swap(x)
}

mask_vector :: proc(x: Mask) -> Mask {
	return intrinsics.byte_swap(x)
}

main :: proc() {}
