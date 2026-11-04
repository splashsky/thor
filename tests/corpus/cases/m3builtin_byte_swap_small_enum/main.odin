package main

import intrinsics "base:intrinsics"

E :: enum u8 {One = 1}
f :: proc(e: E) {
	_ = intrinsics.byte_swap(e)
}

main :: proc() {}
