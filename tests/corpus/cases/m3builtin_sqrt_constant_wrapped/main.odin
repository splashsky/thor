package main

import intrinsics "base:intrinsics"

F :: distinct f32

#assert(intrinsics.sqrt((4.0)) == 2.0)
#assert(intrinsics.sqrt((2.0)) == 1.4142135623730951)
#assert(intrinsics.sqrt((F(9.0))) == F(3.0))
#assert(intrinsics.sqrt((0.0)) == 0.0)

main :: proc() {}
