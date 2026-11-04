package main

import intrinsics "base:intrinsics"

Box :: struct($T: typeid, $N: int) {value: [N]T}
Alias :: Box(i32, 3)
#assert(intrinsics.type_polymorphic_record_parameter_count(Alias) == 2)
#assert(intrinsics.type_polymorphic_record_parameter_count((Alias)) == 2)

main :: proc() {}
