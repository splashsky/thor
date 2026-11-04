package main

import intrinsics "base:intrinsics"

A :: intrinsics.type_elem_type(([3]i32))
B :: intrinsics.type_elem_type((^f64))
C :: intrinsics.type_elem_type((complex64))
D :: intrinsics.type_elem_type((string))

f :: proc() {
	a: A = 1
	b: B = 2
	c: C = 3
	d: D = ""
	_ = a
	_ = b
	_ = c
	_ = d
}

main :: proc() {}
