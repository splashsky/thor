package main

import intrinsics "base:intrinsics"

Box :: struct($T: typeid, $N: int) {value: [N]T}
Alias :: Box(i32, 3)
#assert(intrinsics.type_polymorphic_record_parameter_value(Alias, 0) == i32)
#assert(intrinsics.type_polymorphic_record_parameter_value(Alias, 1) == 3)

main :: proc() {}
