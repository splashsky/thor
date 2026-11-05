package main

import "base:intrinsics"

Trap :: (intrinsics.debug_trap)
Length :: (len)
Value :: (Length)(("abc"))
#assert((Value) == (3))

main :: proc() {}
