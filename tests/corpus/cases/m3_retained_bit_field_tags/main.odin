package main

#assert(bit_field u8 {a: u8 | 3 `first`} == bit_field u8 {a: u8 | 3 "other"})

main :: proc() {}
