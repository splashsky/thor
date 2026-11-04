package main
import intrinsics "base:intrinsics"
Alias :: i32
Box :: struct($T: typeid) {value: T}
#assert(!intrinsics.type_is_specialization_of(i32, Alias))
#assert(!intrinsics.type_is_specialization_of(Box(i32), Box(i32)))
main :: proc() {}
