package main

import "base:intrinsics"

Inner :: struct { field: i32 }
Outer :: struct { using inner: ^Inner, other: bool }
Has_Field :: intrinsics.type_has_field
Field_Type :: intrinsics.type_field_type

#assert(Has_Field(Outer, "field"))
#assert(Has_Field(Outer, "other"))
#assert(!Has_Field(Outer, "missing"))
#assert(Field_Type(Outer, "field") == i32)
#assert(Field_Type(Outer, "other") == bool)

main :: proc() {}
