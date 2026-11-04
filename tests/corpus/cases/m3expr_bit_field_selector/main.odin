package main

Bits :: bit_field u16 {a: u8 | 3, b: u8 | 5}
Outer :: struct {using bits: Bits}

read :: proc(value: Bits, pointer: ^Bits, outer: Outer) -> (u8, u8, u8) {
	return value.a, pointer.b, outer.a
}

main :: proc() {
	bits: Bits
	bits.a = 3
	bits.b = 7
	a, b, c := read(bits, &bits, Outer{bits})
	assert(a == 3 && b == 7 && c == 3)
}
