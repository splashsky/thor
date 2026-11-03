package main

#assert(union {i32, string} == union {i32, string})
#assert(union {i32, string} != union {string, i32})
#assert(size_of(union {^int}) == size_of(^int))
#assert(size_of(union {rawptr}) == size_of(rawptr))
#assert(align_of(union {}) == 1)
#assert(size_of(union {[7]u8, u32}) == 12)

main :: proc() {}
