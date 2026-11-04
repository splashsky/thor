package main

import "base:runtime"

Named :: distinct int
Alias :: int
Index :: enum {A, B}
Record :: struct {x: int}

variant :: proc(t: typeid, size, align: int) -> int {
	info := type_info_of(t)
	assert(info.size == size && info.align == align)
	switch value in info.variant {
	case runtime.Type_Info_Named: return 1
	case runtime.Type_Info_Boolean: return 2
	case runtime.Type_Info_Integer: return 3
	case runtime.Type_Info_Rune: return 4
	case runtime.Type_Info_Float: return 5
	case runtime.Type_Info_Complex: return 6
	case runtime.Type_Info_Quaternion: return 7
	case runtime.Type_Info_String: return 8
	case runtime.Type_Info_Any: return 9
	case runtime.Type_Info_Type_Id: return 10
	case runtime.Type_Info_Pointer: return 11
	case runtime.Type_Info_Multi_Pointer: return 12
	case runtime.Type_Info_Array: return 13
	case runtime.Type_Info_Dynamic_Array: return 14
	case runtime.Type_Info_Fixed_Capacity_Dynamic_Array: return 15
	case runtime.Type_Info_Slice: return 16
	case runtime.Type_Info_Map: return 17
	case runtime.Type_Info_Procedure: return 18
	case runtime.Type_Info_Struct: return 19
	case runtime.Type_Info_Union: return 20
	case runtime.Type_Info_Enum: return 21
	case runtime.Type_Info_Bit_Set: return 22
	case runtime.Type_Info_Simd_Vector: return 23
	case runtime.Type_Info_Matrix: return 24
	case runtime.Type_Info_Bit_Field: return 25
	case runtime.Type_Info_Enumerated_Array: return 26
	case runtime.Type_Info_Parameters: return 27
	case runtime.Type_Info_Soa_Pointer: return 28
	}
	return 0
}

main :: proc() {
	assert(variant(typeid_of(Named), size_of(Named), align_of(Named)) == 1)
	assert(variant(typeid_of(Alias), size_of(Alias), align_of(Alias)) == 3)
	assert(variant(typeid_of(bool), size_of(bool), align_of(bool)) == 2)
	assert(variant(typeid_of((int)), size_of((int)), align_of((int))) == 3)
	assert(variant(typeid_of(rune), size_of(rune), align_of(rune)) == 4)
	assert(variant(typeid_of(f32), size_of(f32), align_of(f32)) == 5)
	assert(variant(typeid_of(complex64), size_of(complex64), align_of(complex64)) == 6)
	assert(variant(typeid_of(quaternion128), size_of(quaternion128), align_of(quaternion128)) == 7)
	assert(variant(typeid_of(cstring16), size_of(cstring16), align_of(cstring16)) == 8)
	assert(variant(typeid_of(any), size_of(any), align_of(any)) == 9)
	assert(variant(typeid_of(typeid), size_of(typeid), align_of(typeid)) == 10)
	assert(variant(typeid_of(rawptr), size_of(rawptr), align_of(rawptr)) == 11)
	assert(variant(typeid_of(^int), size_of(^int), align_of(^int)) == 11)
	assert(variant(typeid_of([^]int), size_of([^]int), align_of([^]int)) == 12)
	assert(variant(typeid_of([4]u8), size_of([4]u8), align_of([4]u8)) == 13)
	assert(variant(typeid_of([Index]u8), size_of([Index]u8), align_of([Index]u8)) == 26)
	assert(variant(typeid_of([dynamic]u8), size_of([dynamic]u8), align_of([dynamic]u8)) == 14)
	assert(variant(typeid_of([dynamic; 4]u8), size_of([dynamic; 4]u8), align_of([dynamic; 4]u8)) == 15)
	assert(variant(typeid_of([]u8), size_of([]u8), align_of([]u8)) == 16)
	assert(variant(typeid_of(map[int]int), size_of(map[int]int), align_of(map[int]int)) == 17)
	assert(variant(typeid_of(proc(int)), size_of(proc(int)), align_of(proc(int))) == 18)
	assert(variant(typeid_of(struct{x: int}), size_of(struct{x: int}), align_of(struct{x: int})) == 19)
	assert(variant(typeid_of(#soa[4]Record), size_of(#soa[4]Record), align_of(#soa[4]Record)) == 19)
	assert(variant(typeid_of(#soa^(#soa[4]Record)), size_of(#soa^(#soa[4]Record)), align_of(#soa^(#soa[4]Record))) == 28)
	assert(variant(typeid_of(union{int, string}), size_of(union{int, string}), align_of(union{int, string})) == 20)
	assert(variant(typeid_of(enum{A, B}), size_of(enum{A, B}), align_of(enum{A, B})) == 21)
	assert(variant(typeid_of(bit_set[0..=7]), size_of(bit_set[0..=7]), align_of(bit_set[0..=7])) == 22)
	assert(variant(typeid_of(#simd[4]f32), size_of(#simd[4]f32), align_of(#simd[4]f32)) == 23)
	assert(variant(typeid_of(matrix[2, 2]f32), size_of(matrix[2, 2]f32), align_of(matrix[2, 2]f32)) == 24)
	assert(variant(typeid_of(bit_field u8 {a: u8 | 1}), size_of(bit_field u8 {a: u8 | 1}), align_of(bit_field u8 {a: u8 | 1})) == 25)
}
