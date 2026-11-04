package main

import "base:intrinsics"

main :: proc() {
	n: u32be
	_ = intrinsics.atomic_add((&n), u32be(1))
}
