package main

import "base:intrinsics"

f :: proc(p: ^i32, order: intrinsics.Atomic_Memory_Order) {
	_ = intrinsics.atomic_exchange_explicit(p, 7, order)
}

main :: proc() {}
