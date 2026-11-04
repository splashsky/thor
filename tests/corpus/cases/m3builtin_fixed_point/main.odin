package main

import intrinsics "base:intrinsics"

f :: proc(a, b: i16) {
	x: i16 = intrinsics.fixed_point_mul(a, b, 1)
	y: i16 = intrinsics.fixed_point_div((a), (b), (16))
	z: i16 = intrinsics.fixed_point_mul_sat(a, b, 8)
	w: i16 = intrinsics.fixed_point_div_sat(a, b, 8)
	k: i16 = intrinsics.fixed_point_mul(2, b, 2)
	l: i16 = intrinsics.fixed_point_mul(a, 2, 2)
	_ = x
	_ = y
	_ = z
	_ = w
	_ = k
	_ = l
}

main :: proc() {}
