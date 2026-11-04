package main

import intrinsics "base:intrinsics"

Flag :: enum { First, Second }
Set :: bit_set[Flag]
Element :: intrinsics.type_bit_set_elem_type((Set))
Range_Set :: bit_set[0..<7]
Range_Element :: intrinsics.type_bit_set_elem_type((Range_Set))

f :: proc() {
	a: Element = .First
	b: Range_Element = 3
	_ = a
	_ = b
}

main :: proc() {}
