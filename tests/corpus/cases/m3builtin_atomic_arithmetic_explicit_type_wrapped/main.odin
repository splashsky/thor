package main

import "base:intrinsics"

main :: proc() {
	n: f32
	_ = (intrinsics.atomic_sub_explicit((&n), (1), (.Relaxed)))
}
