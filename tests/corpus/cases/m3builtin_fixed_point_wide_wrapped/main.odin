package main

import "base:intrinsics"

Signed :: distinct i64
Unsigned :: distinct u64

f :: proc(a, b: Signed, x, y: Unsigned, c, d: i128, u, v: u128) {
	_ = (intrinsics.fixed_point_mul((a), (b), (64)))
	_ = (intrinsics.fixed_point_div((x), (y), (64)))
	_ = (intrinsics.fixed_point_mul_sat((c), (d), (128)))
	_ = (intrinsics.fixed_point_div_sat((u), (v), (128)))
}

main :: proc() {}
