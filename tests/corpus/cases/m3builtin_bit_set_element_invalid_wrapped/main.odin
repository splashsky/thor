package main

import intrinsics "base:intrinsics"

f :: proc(x: int) {
	_ = intrinsics.type_bit_set_elem_type((x))
	_ = intrinsics.type_bit_set_elem_type((int))
}

main :: proc() {}
