package main

import intrinsics "base:intrinsics"

Box :: struct($T: typeid, $N: int) {value: [N]T}
Named :: distinct Box(i32, 3)
#assert((intrinsics.type_polymorphic_record_parameter_count((Named))) == 2)
#assert((intrinsics.type_polymorphic_record_parameter_value((Named), (0))) == i32)
#assert((intrinsics.type_polymorphic_record_parameter_value((Named), (1))) == 3)
main :: proc() {}
