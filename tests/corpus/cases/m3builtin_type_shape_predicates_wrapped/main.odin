package main

import "base:intrinsics"

E :: enum {A, B}
U :: union {int, string}
A :: [E]int

#assert((intrinsics.type_is_enumerated_array((A))))
#assert(!(intrinsics.type_is_enumerated_array(([2]int))))
#assert((intrinsics.type_is_union((U))))
#assert(!(intrinsics.type_is_union((int))))

main :: proc() {}
