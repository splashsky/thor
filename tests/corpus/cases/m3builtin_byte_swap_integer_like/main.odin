package main

import intrinsics "base:intrinsics"

E :: enum u16 {One = 1}
S :: bit_set[0..<7; u16]

f :: proc(e: E, s: S) {
	a: E = intrinsics.byte_swap(e)
	b: S = intrinsics.byte_swap((s))
	c: E = intrinsics.byte_swap(E.One)
	_ = a
	_ = b
	_ = c
}

main :: proc() {}
