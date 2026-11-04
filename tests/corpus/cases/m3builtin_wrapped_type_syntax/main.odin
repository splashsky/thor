package main

import "base:intrinsics"

#assert(size_of(struct {field: i32}) == size_of((struct {field: i32})))
#assert(size_of(^i32) == size_of((^i32)))
#assert(intrinsics.type_has_field(struct {field: i32}, "field"))
#assert(intrinsics.type_has_field((struct {field: i32}), ("field")))
#assert(offset_of((struct {field: i32}), (field)) == 0)
#assert(offset_of_by_string((struct {field: i32}), ("field")) == 0)

main :: proc() {}
