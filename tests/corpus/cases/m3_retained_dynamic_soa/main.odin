package main

Point :: struct {x: u8, y: u32}
Dynamic :: #soa[dynamic]Point
Slice :: #soa[]Point

#assert(Dynamic != Slice)
#assert(size_of(Dynamic) == 6 * size_of(uintptr))
#assert(align_of(Dynamic) == align_of(uintptr))

main :: proc() {}
