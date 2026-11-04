package main

import "base:intrinsics"

Word :: distinct u16
small :: bit_set[0..<8]
wide :: bit_set[0..<9]
explicit :: bit_set[0..<8; Word]
array_backed :: bit_set[0..<100; [2]u64]

#assert(intrinsics.type_bit_set_underlying_type(small) == u8)
#assert(intrinsics.type_bit_set_underlying_type(wide) == u16)
#assert(intrinsics.type_bit_set_underlying_type(explicit) == Word)
#assert(intrinsics.type_bit_set_underlying_type(array_backed) == [2]u64)

main :: proc() {}
