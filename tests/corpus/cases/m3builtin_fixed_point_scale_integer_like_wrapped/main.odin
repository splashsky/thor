package main

import intrinsics "base:intrinsics"

Kind :: enum u8 {One = 1}
Flags :: bit_set[0..<7; u8]
main :: proc() {
	value: i16
	_ = (intrinsics.fixed_point_mul((value), (value), (Kind.One)))
	_ = (intrinsics.fixed_point_mul((value), (value), (Flags{0})))
}
