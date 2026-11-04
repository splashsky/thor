package main

import intrinsics "base:intrinsics"

main :: proc() {
	_, _ = intrinsics.overflow_sub((2.0), (1))
}
