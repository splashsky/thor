package main

Bits :: bit_field u16 {a: u8 | 3, b: u8 | 5}
Outer :: struct {h: u8, using bits: Bits}
Pointer_Outer :: struct {using bits: ^Bits}
#assert(offset_of(Outer, bits) == 2)

main :: proc() {
	o: Outer
	o.a = 3
	o.b = 7
	assert(o.bits.b == 7)
	p: Pointer_Outer
	_ = p.b
}
