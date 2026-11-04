package main

Proc_Type :: proc(i32)
Proc_Alias :: Proc_Type
Bits :: bit_field u8 {a: u8 | 1}
Bits_Alias :: Bits

main :: proc() {
	p: Proc_Type
	q: Proc_Alias
	x: Bits
	y: Bits_Alias
	_ = p^
	_ = (q)^
	_ = x^
	_ = (y)^
	anonymous_proc: Anonymous_Proc
	anonymous_bits: Anonymous_Bits
	_ = f^
	_ = (anonymous_proc)^
	_ = raw_bits^
	_ = (anonymous_bits)^
}

f :: proc(i32) {}
raw_bits: bit_field u8 {a: u8 | 1}
Anonymous_Proc :: type_of(f)
Anonymous_Bits :: type_of(raw_bits)
