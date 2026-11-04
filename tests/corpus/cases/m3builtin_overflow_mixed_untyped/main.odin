package main

import intrinsics "base:intrinsics"

main :: proc() {
	_, _ = intrinsics.overflow_add(1, 2.0)
}
