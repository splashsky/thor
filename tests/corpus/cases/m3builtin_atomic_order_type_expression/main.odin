package main

import "base:intrinsics"

f :: proc(p: ^i32) {
	_ = intrinsics.atomic_exchange_explicit(p, 1, bool)
}

main :: proc() {}
