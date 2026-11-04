package main

import "base:intrinsics"

Bits :: distinct u16

main :: proc() {
	a8, b8: #simd[8]u8
	a16, b16: #simd[4]i16
	a32, b32: #simd[4]f32
	a64, b64: #simd[2]f64
	ab, bb: #simd[8]bool
	an, bn: #simd[4]Bits
	r8 := intrinsics.simd_lanes_ne(a8, b8)
	r16 := intrinsics.simd_lanes_ne(a16, b16)
	r32 := intrinsics.simd_lanes_ne(a32, b32)
	r64 := intrinsics.simd_lanes_ne(a64, b64)
	rb := intrinsics.simd_lanes_ne(ab, bb)
	rn := intrinsics.simd_lanes_ne(an, bn)
	#assert(type_of(r8) == #simd[8]u8)
	#assert(type_of(r16) == #simd[4]u16)
	#assert(type_of(r32) == #simd[4]u32)
	#assert(type_of(r64) == #simd[2]u64)
	#assert(type_of(rb) == #simd[8]u8)
	#assert(type_of(rn) == #simd[4]u16)
}
