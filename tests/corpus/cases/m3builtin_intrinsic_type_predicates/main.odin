package main

import "base:intrinsics"

Array_Check :: intrinsics.type_is_array
Array :: distinct [3]i32
Unsigned_Enum :: enum u8 {First, Second}
Signed_Enum :: enum i8 {First, Second}
Procedure :: proc()
Record :: struct {first, second: int, _: u8}
Empty :: struct {}

main :: proc() {
	#assert(Array_Check(Array))
	#assert(!Array_Check([]i32))
	#assert(!Array_Check([Unsigned_Enum]i32))
	#assert(intrinsics.type_is_integer(i32))
	#assert(intrinsics.type_is_integer(rune))
	#assert(!intrinsics.type_is_integer(Unsigned_Enum))
	#assert(intrinsics.type_is_unsigned(u32))
	#assert(intrinsics.type_is_unsigned(Unsigned_Enum))
	#assert(!intrinsics.type_is_unsigned(Signed_Enum))
	#assert(!intrinsics.type_is_unsigned(i32))
	#assert(intrinsics.type_is_proc(Procedure))
	#assert(!intrinsics.type_is_proc(^Procedure))
	#assert(intrinsics.type_is_internally_pointer_like(^int))
	#assert(intrinsics.type_is_internally_pointer_like([^]int))
	#assert(intrinsics.type_is_internally_pointer_like(rawptr))
	#assert(intrinsics.type_is_internally_pointer_like(cstring))
	#assert(intrinsics.type_is_internally_pointer_like(Procedure))
	#assert(!intrinsics.type_is_internally_pointer_like([]int))
	#assert(intrinsics.type_struct_field_count(Record) == 3)
	#assert(intrinsics.type_struct_field_count(Empty) == 0)
}
