package main

import "base:intrinsics"

Record :: struct {field: i32}
value: Record
Bare :: intrinsics.type_field_type(type_of(value), "field")
Wrapped :: intrinsics.type_field_type((type_of(value)), ("field"))
#assert(Bare == i32)
#assert(Wrapped == i32)

main :: proc() {}
