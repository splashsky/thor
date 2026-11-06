package main

import "base:intrinsics"

E :: (enum {A = (1), B = (2), C = (4)})
F :: (enum {B = (2), A = (1)})
Wrong_Value :: (enum {A = (2)})
Wrong_Base :: (enum (u8) {A = (1)})
U :: (union {(int), (string), (bool)})
Prefix :: (union {(int), (string)})
Reordered :: (union {(string), (int)})
NoNil :: (union #no_nil {(int), (string)})

#assert((intrinsics.type_is_superset_of((E), (F))))
#assert(!(intrinsics.type_is_superset_of((F), (E))))
#assert(!(intrinsics.type_is_superset_of((E), (Wrong_Value))))
#assert(!(intrinsics.type_is_superset_of((E), (Wrong_Base))))
#assert((intrinsics.type_is_superset_of((E), (E))))
#assert((intrinsics.type_is_superset_of((U), (Prefix))))
#assert(!(intrinsics.type_is_superset_of((Prefix), (U))))
#assert(!(intrinsics.type_is_superset_of((U), (Reordered))))
#assert(!(intrinsics.type_is_superset_of((U), (NoNil))))
#assert((intrinsics.type_is_superset_of((int), (int))))
main :: proc() {}
