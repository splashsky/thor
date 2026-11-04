package main

import intrinsics "base:intrinsics"

main :: proc() {
	_, _ = intrinsics.overflow_mul(2.0, 'a')
}
