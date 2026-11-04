package simd_bindings

import "base:intrinsics"

probe :: proc(v, n: #simd[4]u32) -> u32 {
	shifted := intrinsics.simd_shr(intrinsics.simd_shl(v, n), n)
	mask := intrinsics.simd_lanes_ne(intrinsics.simd_bit_xor(shifted, v), v)
	return intrinsics.simd_reduce_or(mask)
}
