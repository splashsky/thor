package main

Minimum :: (struct #min_field_align((4)) { a: (u8), b: (u8), c: (u64) })
Maximum :: (struct #max_field_align((4)) { a: (u8), b: (u64), c: (u8) })
Raw :: (struct #raw_union #min_field_align((8)) #max_field_align((8)) { a: (u8), b: (u32) })
Outer :: (struct { a: (u8), b: (Maximum), c: (u8) })

#assert((size_of((Minimum)) == 16) && (align_of((Minimum)) == 8))
#assert((offset_of((Minimum), b) == 4) && (offset_of((Minimum), c) == 8))
#assert((size_of((Maximum)) == 16) && (align_of((Maximum)) == 4))
#assert((offset_of((Maximum), b) == 4) && (offset_of((Maximum), c) == 12))
#assert((size_of((Raw)) == 8) && (align_of((Raw)) == 8) && (offset_of((Raw), b) == 0))
#assert((size_of((Outer)) == 24) && (align_of((Outer)) == 4) && (offset_of((Outer), b) == 4))
#assert(size_of(([2](Maximum))) == 32)
