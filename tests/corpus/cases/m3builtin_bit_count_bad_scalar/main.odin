package main

import "base:intrinsics"

f :: proc(x: f32) {
	_ = intrinsics.count_ones((x))
}

main :: proc() {}
