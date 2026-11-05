package main

import intrinsics "base:intrinsics"

Box :: struct($T: typeid) {value: T}
Bad :: (intrinsics.type_polymorphic_record_parameter_value((Box), (0)))
main :: proc() {}
