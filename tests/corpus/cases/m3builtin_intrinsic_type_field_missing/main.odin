package main

import "base:intrinsics"

S :: struct { field: i32 }
Bad :: intrinsics.type_field_type(S, "missing")

main :: proc() {}
