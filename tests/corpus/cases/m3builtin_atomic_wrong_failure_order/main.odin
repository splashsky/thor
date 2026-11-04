package main

import "base:intrinsics"

f :: proc(p: ^i32, invalid: bool) {
	_, _ = intrinsics.atomic_compare_exchange_weak_explicit((p), (1), (2), (.Acquire), (invalid))
}

main :: proc() {}
