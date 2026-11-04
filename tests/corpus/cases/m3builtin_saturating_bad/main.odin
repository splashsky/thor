package main

import intrinsics "base:intrinsics"

f :: proc(a, b: f32) {
	_ = intrinsics.saturating_add(a, b)
}

main :: proc() {}
