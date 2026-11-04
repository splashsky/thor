package main

Bits :: bit_field u16 {a: u8 | 3, b: u8 | 5}
Outer :: struct {h: u8, using bits: Bits}

#assert(offset_of(Outer, a) == 2)
#assert(offset_of_by_string(Outer, "a") == 2)

main :: proc() {}
