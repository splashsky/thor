package main

import intrinsics "base:intrinsics"

E :: enum i32 { A, B }
N :: distinct f32

#assert(intrinsics.type_is_float((N)))
#assert(!intrinsics.type_is_float((E)))
#assert(intrinsics.type_is_numeric((E)))
#assert(intrinsics.type_is_numeric(([2]complex64)))
#assert(!intrinsics.type_is_numeric(([]int)))
#assert(intrinsics.type_is_ordered((E)))
#assert(intrinsics.type_is_ordered((rawptr)))
#assert(intrinsics.type_is_ordered((^int)))
#assert(!intrinsics.type_is_ordered(([2]int)))
#assert(intrinsics.type_is_ordered_numeric((E)))
#assert(!intrinsics.type_is_ordered_numeric((string)))
#assert(intrinsics.type_is_enum((E)))
#assert(!intrinsics.type_is_enum((int)))

main :: proc() {}
