package main

Record :: struct {number: f32, text: string}
Raw_Integer :: struct #raw_union {value: int}
Raw_Simple :: struct #raw_union #simple {value: f32}
Records :: #soa[4]Record
Integer_Record :: struct {value: int}
Integer_Records :: #soa[4]Integer_Record
Raw_Records :: struct #raw_union {value: Integer_Records}

main :: proc() {
	a, b: Record
	c, d: Raw_Integer
	e, f: Raw_Simple
	flags, other_flags: bit_set[0..<4]
	bits, other_bits: bit_field u8 {value: u8 | 1}
	p, q: #soa^Records
	r, s: Raw_Records
	_ = a == b
	_ = c == d
	_ = e == f
	_ = flags == other_flags
	_ = bits == other_bits
	_ = p == q
	_ = r == s
}
