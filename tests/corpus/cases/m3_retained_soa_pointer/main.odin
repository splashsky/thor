package main

Point :: struct {x: u8, y: u32}
Slice :: #soa[]Point
Pointer :: #soa^Slice

#assert(Pointer == #soa^Slice)
#assert(Pointer != ^Slice)
#assert(size_of(Pointer) == 2 * size_of(int))
#assert(align_of(Pointer) == align_of(int))

main :: proc() {}
