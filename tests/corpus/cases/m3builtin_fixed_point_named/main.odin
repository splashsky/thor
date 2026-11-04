package main

import intrinsics "base:intrinsics"

I :: distinct i16
f :: proc(a, b: I) {
	x: I = intrinsics.fixed_point_mul(a, b, 8)
	y: I = intrinsics.fixed_point_div((a), (b), 8)
	z: I = intrinsics.fixed_point_mul_sat(a, b, 8)
	w: I = intrinsics.fixed_point_div_sat(a, b, 8)
	_ = x
	_ = y
	_ = z
	_ = w
}

main :: proc() {}
