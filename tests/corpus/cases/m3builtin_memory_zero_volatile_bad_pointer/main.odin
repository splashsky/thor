package main

import intrinsics "base:intrinsics"

f :: proc(n: int) {
	intrinsics.mem_zero_volatile(n, 1)
}

main :: proc() {}
