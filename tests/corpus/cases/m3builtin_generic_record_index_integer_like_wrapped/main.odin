package main

import intrinsics "base:intrinsics"

Box :: struct($T: typeid) {value: T}
Kind :: enum u8 {One = 1}
Flags :: bit_set[0..<7; u8]
main :: proc() {
	_ = (intrinsics.type_polymorphic_record_parameter_value((Box(i32)), (Kind.One)))
	_ = (intrinsics.type_polymorphic_record_parameter_value((Box(i32)), (Flags{0})))
}
