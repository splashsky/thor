package main

import "base:intrinsics"

Add :: intrinsics.overflow_add

add :: proc(x: i32) -> (i32, bool) {
	return Add(x, 2)
}

subtract :: proc(x, y: u64) -> (u64, bool) {
	return intrinsics.overflow_sub(x, y)
}

multiply :: proc(x, y: int) -> (int, bool) {
	return intrinsics.overflow_mul(x, y)
}

main :: proc() {}
