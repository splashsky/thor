package main
import "base:intrinsics"

S :: struct {x: int}
U :: union {int, string}
N :: union #no_nil {int, string}
H :: union #shared_nil {^int, [^]int}
HD :: union #shared_nil {([dynamic]int)}
E :: enum {A, B}
B :: bit_set[E]
Bits :: bit_field u8 {x: u8 | 1}
Distinct :: distinct [dynamic]int
Alias :: U

#assert(intrinsics.type_has_nil((^int)))
#assert(intrinsics.type_has_nil(([^]int)))
#assert(intrinsics.type_has_nil(([]int)))
#assert(intrinsics.type_has_nil(([dynamic]int)))
#assert(intrinsics.type_has_nil((map[int]int)))
#assert(intrinsics.type_has_nil((proc())))
#assert(intrinsics.type_has_nil((rawptr)))
#assert(intrinsics.type_has_nil((typeid)))
#assert(intrinsics.type_has_nil((any)))
#assert(intrinsics.type_has_nil((cstring)))
#assert(intrinsics.type_has_nil((cstring16)))
#assert(intrinsics.type_has_nil((U)))
#assert(!intrinsics.type_has_nil((N)))
#assert(intrinsics.type_has_nil((H)))
#assert(intrinsics.type_has_nil((HD)))
#assert(intrinsics.type_has_nil((E)))
#assert(intrinsics.type_has_nil((B)))
#assert(!intrinsics.type_has_nil((S)))
#assert(!intrinsics.type_has_nil((Bits)))
#assert(!intrinsics.type_has_nil(([2]int)))
#assert(!intrinsics.type_has_nil(([dynamic; 2]int)))
#assert(!intrinsics.type_has_nil((matrix[2, 2]int)))
#assert(!intrinsics.type_has_nil((#simd[4]int)))
#assert(!intrinsics.type_has_nil((#soa[2]S)))
#assert(intrinsics.type_has_nil((#soa[]S)))
#assert(intrinsics.type_has_nil((#soa[dynamic]S)))
#assert(intrinsics.type_has_nil((#soa^#soa[]S)))
#assert(intrinsics.type_has_nil((Distinct)))
#assert(intrinsics.type_has_nil((Alias)))
main :: proc() {}
