package main

import "base:intrinsics"
Swap :: intrinsics.byte_swap

main :: proc() {
	_ = Swap(u8(1))
	_ = Swap(i8(1))
	_ = Swap(byte(1))
	_ = Swap(bool(true))
	_ = Swap(b8(true))
}
