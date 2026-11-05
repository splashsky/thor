package main

import "base:intrinsics"

f :: proc(feature: string, value: int) {
	_ = (intrinsics.has_target_feature((feature)))
	_ = (intrinsics.has_target_feature((value)))
	_ = (intrinsics.has_target_feature((1)))
	_ = (intrinsics.has_target_feature((int)))
}

main :: proc() {}
