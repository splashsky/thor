package main

import intrinsics "base:intrinsics"

main :: proc() {
	value: i64
	_ = (intrinsics.fixed_point_div((value), (value), (65)))
}
