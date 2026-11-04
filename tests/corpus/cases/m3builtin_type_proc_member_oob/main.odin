package main

import intrinsics "base:intrinsics"

P :: proc(i32)
T :: intrinsics.type_proc_parameter_type(P, 1)

main :: proc() {}
