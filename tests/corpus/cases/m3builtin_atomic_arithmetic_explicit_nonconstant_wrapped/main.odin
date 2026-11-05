package main

import "base:intrinsics"

main :: proc() {
	n: i32
	order := intrinsics.Atomic_Memory_Order.Relaxed
	_ = (intrinsics.atomic_xor_explicit((&n), (1), (order)))
}
