package main

import intrinsics "base:intrinsics"

Box :: struct($T: typeid) {value: T}
Bad :: (intrinsics.type_polymorphic_record_parameter_value((Box(i32)), (true)))
main :: proc() {}
