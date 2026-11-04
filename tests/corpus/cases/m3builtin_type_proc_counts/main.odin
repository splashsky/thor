package main

import intrinsics "base:intrinsics"

P :: proc(x: i32, _: i32) -> (r: i32)
#assert(intrinsics.type_proc_parameter_count(P) == 2)
#assert(intrinsics.type_proc_return_count((P)) == 1)

main :: proc() {}
