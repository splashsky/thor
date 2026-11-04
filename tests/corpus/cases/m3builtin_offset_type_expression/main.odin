package main

Record :: struct {padding: u8, field: i32}
value: Record
#assert(offset_of(type_of(value), field) == 4)
#assert(offset_of((type_of(value)), (field)) == 4)
#assert(offset_of_by_string(type_of(value), "field") == 4)
#assert(offset_of_by_string((type_of(value)), ("field")) == 4)

main :: proc() {}
