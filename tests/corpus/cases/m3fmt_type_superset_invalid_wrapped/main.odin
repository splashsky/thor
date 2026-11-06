package main

import "base:intrinsics"
E :: (enum {A})
U :: (union {(int), (string)})
#assert((intrinsics.type_is_superset_of((E), (U))))
main :: proc() {}
