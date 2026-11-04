package literal

import "../diagnostic"

Error :: enum {
	None,
	Invalid_Source,
	Invalid_Token,
	Insufficient_Buffer,
}

Text_Result :: struct {
	byte_count: int,
	rune_value: rune,
	has_errors: bool,
	diagnostic: diagnostic.Message,
}

Number_Kind :: enum {
	Integer,
	Decimal,
	Bit_Pattern,
	Invalid_Imaginary_Magnitude,
}

Imaginary_Axis :: enum {
	None,
	I,
	J,
	K,
}

Number :: struct {
	kind: Number_Kind,
	base: u8,
	digits: []u8,
	fraction_digits: u64,
	exponent_negative: bool,
	exponent_digits: []u8,
	imaginary: Imaginary_Axis,
}

Number_Result :: struct {
	number: Number,
	byte_count: int,
	has_errors: bool,
	diagnostic: diagnostic.Message,
}
