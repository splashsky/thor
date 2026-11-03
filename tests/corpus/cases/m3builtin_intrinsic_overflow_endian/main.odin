package main

import "base:intrinsics"

main :: proc() {
	_, _ = intrinsics.overflow_add(u32be(1), u32be(2))
}
