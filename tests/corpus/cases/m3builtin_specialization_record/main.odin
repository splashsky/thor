package main
import intrinsics "base:intrinsics"
Box :: struct($T: typeid) {value: T}
Alias :: Box(i32)
#assert(intrinsics.type_is_specialization_of(Alias, Box))
main :: proc() {}
