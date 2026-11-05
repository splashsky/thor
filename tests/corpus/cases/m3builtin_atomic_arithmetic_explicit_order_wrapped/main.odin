package main

import "base:intrinsics"

main :: proc() {
	n: f32
	_ = (intrinsics.atomic_add_explicit((&n), (1), (intrinsics.Atomic_Memory_Order(6))))
}
