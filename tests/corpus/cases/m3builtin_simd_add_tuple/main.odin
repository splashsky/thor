package main

import "base:intrinsics"
Add :: intrinsics.simd_add

main :: proc() {
	_ = Add(expand_values([2]int{1, 2}), 1)
}
