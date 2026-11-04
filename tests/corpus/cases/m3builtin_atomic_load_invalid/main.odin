package main

import "base:intrinsics"

S :: struct {x: i32}
main :: proc() {
	x: S
	_ = intrinsics.atomic_load(&x)
	_ = intrinsics.atomic_load(42)
}
