package main

import "base:intrinsics"

main :: proc() {
	_, _ = intrinsics.overflow_sub(i32(1), u32(2))
}
