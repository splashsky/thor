package main

import intrinsics "base:intrinsics"

E :: enum u8 {One = 1}
S :: bit_set[0..<7; u8]

f :: proc(e: E, s: S) {
	a: E = intrinsics.count_ones(e)
	b: S = intrinsics.count_zeros(s)
	c: E = intrinsics.count_leading_zeros((e))
	d: S = intrinsics.count_trailing_zeros((s))
	g: E = intrinsics.count_leading_ones(e)
	h: S = intrinsics.count_trailing_ones(s)
	i: E = intrinsics.reverse_bits(e)
	j: E = intrinsics.reverse_bits(E.One)
	_ = a
	_ = b
	_ = c
	_ = d
	_ = g
	_ = h
	_ = i
	_ = j
}

main :: proc() {}
