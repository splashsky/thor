package main

import intrinsics "base:intrinsics"

Kind :: enum u8 {One = 1}
Flags :: bit_set[0..<7; u8]
main :: proc() {
	_ = (intrinsics.constant_log2((Kind.One)))
	_ = (intrinsics.constant_log2((Flags{0})))
}
