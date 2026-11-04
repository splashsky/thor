package main

import "base:intrinsics"

#assert(type_of(intrinsics.count_ones(u8(255))) == u8)
#assert(intrinsics.count_ones(u8(255)) == 8)
#assert(intrinsics.count_zeros(u8(1)) == 7)
#assert(intrinsics.count_leading_zeros(u8(1)) == 7)
#assert(intrinsics.count_trailing_zeros(u8(8)) == 3)
#assert(intrinsics.count_leading_ones(u8(255)) == 8)
#assert(intrinsics.count_trailing_ones(u8(3)) == 2)
#assert(intrinsics.count_ones(i8(-1)) == 1)
#assert(intrinsics.count_ones(u128(1) << 100) == 1)

Word :: distinct u32

exercise :: proc(x: Word) -> Word {
	return intrinsics.reverse_bits(intrinsics.count_ones(x))
}

main :: proc() {}
