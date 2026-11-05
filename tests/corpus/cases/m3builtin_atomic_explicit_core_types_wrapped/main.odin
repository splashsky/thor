package main

import intrinsics "base:intrinsics"

Kind :: enum u16 {One}
Bits :: bit_field u16 {field: u16 | 3}
main :: proc() {
	kind: Kind
	bits: Bits
	_ = (intrinsics.atomic_load_explicit((&kind), (.Acquire)))
	_ = (intrinsics.atomic_load_explicit((&bits), (.Acquire)))
}
