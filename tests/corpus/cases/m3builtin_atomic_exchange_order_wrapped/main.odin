package main

import "base:intrinsics"

main :: proc() {
	n: i32
	_ = intrinsics.atomic_exchange_explicit((&n), (7), (intrinsics.Atomic_Memory_Order(-1)))
}
