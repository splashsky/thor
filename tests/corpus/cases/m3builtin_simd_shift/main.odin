package main

import "base:intrinsics"

Value :: distinct i32
Count :: distinct u16

main :: proc() {
	values: #simd[4]Value
	counts: #simd[4]Count
	left := intrinsics.simd_shl(values, counts)
	right := intrinsics.simd_shr(values, counts)
	#assert(type_of(left) == #simd[4]Value)
	#assert(type_of(right) == #simd[4]Value)
}
