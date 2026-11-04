package main

import "base:intrinsics"

Bits :: distinct u16
Vector :: #simd[4]Bits

main :: proc() {
	a, b: Vector
	x, y: #simd[8]bool
	r := intrinsics.simd_bit_xor(a, b)
	s := intrinsics.simd_bit_xor(x, y)
	#assert(type_of(r) == Vector)
	#assert(type_of(s) == #simd[8]bool)
}
