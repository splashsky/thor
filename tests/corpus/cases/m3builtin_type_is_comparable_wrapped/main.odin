package main

import intrinsics "base:intrinsics"

A :: struct { x: int }
B :: struct { x: []int }

#assert(intrinsics.type_is_comparable((int)))
#assert(intrinsics.type_is_comparable(([2]int)))
#assert(intrinsics.type_is_comparable((A)))
#assert(!intrinsics.type_is_comparable(([]int)))
#assert(!intrinsics.type_is_comparable((B)))

main :: proc() {}
