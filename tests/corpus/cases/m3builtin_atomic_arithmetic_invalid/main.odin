package main

import "base:intrinsics"

main :: proc() {
	n: f32
	_ = intrinsics.atomic_sub(&n, f32(1))
}
