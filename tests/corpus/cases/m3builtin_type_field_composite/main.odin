package main

import "base:intrinsics"

Record :: struct {field: ^i32}
Missing :: intrinsics.type_field_type(Record, "missing")

main :: proc() {}
