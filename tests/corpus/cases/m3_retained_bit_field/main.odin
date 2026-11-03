package main

#assert(bit_field u16 {a: u8 | 3, _: u8 | 2, b: bool | 1} ==
        bit_field u16 {a: u8 | 3, _: u8 | 2, b: bool | 1})
#assert(bit_field u16 {a: u8 | 3, _: u8 | 2} !=
        bit_field u16 {a: u8 | 3, _: u8 | 3})
#assert(size_of(bit_field [4]u16 {a: u8 | 8, b: u16 | 16}) == 8)
#assert(align_of(bit_field [4]u16 {a: u8 | 8}) == 2)

main :: proc() {}
