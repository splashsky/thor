package main

import "base:intrinsics"

main :: proc() {
	_, _ = intrinsics.overflow_add(1, 2)
}
