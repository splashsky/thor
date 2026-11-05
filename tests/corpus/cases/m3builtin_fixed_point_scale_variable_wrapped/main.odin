package main

import intrinsics "base:intrinsics"

main :: proc() {
	value: i32
	scale := 1
	_ = (intrinsics.fixed_point_mul((value), (value), (scale)))
}
