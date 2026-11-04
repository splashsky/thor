package main

import "base:intrinsics"

main :: proc() {
	n: i32
	_, _ = intrinsics.atomic_compare_exchange_weak_explicit((&n), (1), (2), (.Release), (.Acquire))
}
