package main

import "base:intrinsics"

main :: proc() {
	_, _ = intrinsics.overflow_mul(f32(1), f32(2))
}
