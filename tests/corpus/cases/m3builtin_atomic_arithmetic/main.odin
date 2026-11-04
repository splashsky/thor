package main

import "base:intrinsics"

main :: proc() {
	n: i32
	b: bool
	_ = intrinsics.atomic_add(&n, 1)
	_ = intrinsics.atomic_sub(&n, 1)
	_ = intrinsics.atomic_and(&n, 1)
	_ = intrinsics.atomic_nand(&n, 1)
	_ = intrinsics.atomic_or(&n, 1)
	_ = intrinsics.atomic_xor(&n, 1)
	_ = intrinsics.atomic_and(&b, true)
}
