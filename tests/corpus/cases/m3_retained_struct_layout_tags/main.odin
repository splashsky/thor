package main

Plain :: struct {a: u8, b: u32}
Packed :: struct #packed {a: u8, b: u32}
Raw :: struct #raw_union {a: u8, b: u32}
Packed_Raw :: struct #packed #raw_union {a: u8, b: u32}
#assert(size_of(Plain) == 8 && align_of(Plain) == 4 && offset_of(Plain, b) == 4)
#assert(size_of(Packed) == 5 && align_of(Packed) == 1 && offset_of(Packed, b) == 1)
#assert(size_of(Raw) == 4 && align_of(Raw) == 4 && offset_of(Raw, b) == 0)
#assert(size_of(Packed_Raw) == 4 && align_of(Packed_Raw) == 1 && offset_of(Packed_Raw, b) == 0)
#assert(struct #packed {a: u8, b: u32} != struct {a: u8, b: u32})
#assert(struct #packed #raw_union {a: u8} != struct #raw_union {a: u8})

main :: proc() {}
