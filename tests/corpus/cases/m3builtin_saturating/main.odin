package main

import intrinsics "base:intrinsics"

I :: distinct i32
f :: proc(a, b: I) {
	x: I = intrinsics.saturating_add(a, b)
	y: I = intrinsics.saturating_sub((a), (b))
	_ = x
	_ = y
}

main :: proc() {}
