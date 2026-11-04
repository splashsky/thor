package main

import intrinsics "base:intrinsics"

f :: proc(p: rawptr, n: int) {
	intrinsics.mem_zero_volatile(p, n)
	intrinsics.mem_zero_volatile((p), (n))
}

main :: proc() {}
