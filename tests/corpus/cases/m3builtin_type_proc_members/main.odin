package main

import intrinsics "base:intrinsics"

P :: proc(i32, bool) -> bool
#assert(intrinsics.type_proc_parameter_type(P, 0) == i32)
#assert(intrinsics.type_proc_parameter_type((P), (1)) == bool)
#assert(intrinsics.type_proc_return_type(P, 0) == bool)

main :: proc() {}
