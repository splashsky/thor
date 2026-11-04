package main

import "base:intrinsics"

V :: #simd[4]u32
B :: #simd[4]bool

counts :: proc(x: V) -> V {
	return intrinsics.count_ones(x) + intrinsics.count_leading_zeros(x)
}

reverse :: proc(x: V) -> V {
	return intrinsics.reverse_bits(x)
}

boolean :: proc(x: B) -> B {
	return intrinsics.count_ones(x)
}

main :: proc() {}
