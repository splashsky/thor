package main

import "base:intrinsics"

S :: struct { field: i32 }
v :: intrinsics.type_has_field(S, 1)

main :: proc() {}
