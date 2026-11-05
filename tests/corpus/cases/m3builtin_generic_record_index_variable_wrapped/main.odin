package main

import intrinsics "base:intrinsics"

Box :: struct($T: typeid) {value: T}
main :: proc() {
	n := 0
	_ = (intrinsics.type_polymorphic_record_parameter_value((Box(i32)), (n)))
}
