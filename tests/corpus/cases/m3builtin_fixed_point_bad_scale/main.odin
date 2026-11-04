package main

import intrinsics "base:intrinsics"

f :: proc(a, b: i16) {
	_ = intrinsics.fixed_point_mul(a, b, 0)
}

main :: proc() {}
