package main

Bits :: bit_field u16 {a: u8 | 3, b: u8 | 5}
Outer :: struct {using bits: Bits, b: u8}

main :: proc() {}
