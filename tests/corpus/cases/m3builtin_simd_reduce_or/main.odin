package main

import "base:intrinsics"

Bits :: distinct u16

main :: proc() {
	integers: #simd[4]i32
	booleans: #simd[8]bool
	named: #simd[4]Bits
	a := intrinsics.simd_reduce_or(integers)
	b := intrinsics.simd_reduce_or(booleans)
	c := intrinsics.simd_reduce_or(named)
	#assert(type_of(a) == i32)
	#assert(type_of(b) == bool)
	#assert(type_of(c) == Bits)
}
