package main

import intrinsics "base:intrinsics"

main :: proc() {
	value: i32
	_ = (intrinsics.fixed_point_div_sat((value), (value), (true)))
}
