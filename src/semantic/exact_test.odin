package semantic

import "core:testing"

import "../literal"

// Reference: m3exact_arithmetic.
@(test)
exact_numbers_keep_radix_and_decimal_value :: proc(t: ^testing.T) {
	scratch := context.allocator
	buffer: [512]u8
	dozenal := literal.Number{base = 12, digits = []u8{10, 11}}
	value, error := exact_number(dozenal, false, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.kind, Exact_Kind.Integer)
	testing.expect_value(t, value.components[0].text, "131")

	fraction := literal.Number{kind = .Decimal, base = 10, digits = []u8{1}, fraction_digits = 1}
	value, error = exact_number(fraction, true, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.kind, Exact_Kind.Rational)
	testing.expect_value(t, value.components[0].text, "1/10")
}

// Reference: m3exact_imaginary.
@(test)
exact_imaginary_comparison_keeps_invalid_components :: proc(t: ^testing.T) {
	scratch := context.allocator
	for axis in ([?]literal.Imaginary_Axis{.I, .J, .K}) {
		invalid := exact_imaginary(axis, {})
		equal, equal_error := exact_compare(.Equal, invalid, invalid, scratch)
		unequal, unequal_error := exact_compare(.Not_Equal, invalid, invalid, scratch)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, unequal_error, Error.None)
		testing.expect_value(t, equal, false)
		testing.expect_value(t, unequal, true)
		valid := exact_imaginary(axis, Exact_Scalar{kind = .Integer, text = "123"})
		equal, equal_error = exact_compare(.Equal, valid, valid, scratch)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, true)
	}
}

// Reference: m3exact_exponent_limit and m3exact_fraction_exponent_limit.
@(test)
exact_decimal_exponent_limits :: proc(t: ^testing.T) {
	buffer: [128]u8
	digits := []u8{1}
	positive := literal.Number{kind = .Decimal, base = 10, digits = digits, exponent_digits = []u8{5, 1, 3}}
	_, error := exact_number(positive, false, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.Invalid_Value)
	negative := literal.Number{kind = .Decimal, base = 10, digits = digits, exponent_negative = true, exponent_digits = []u8{6, 5, 5, 3, 7}}
	_, error = exact_number(negative, false, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.Invalid_Value)
	negative.imaginary = .I
	value, value_error := exact_number(negative, false, buffer[:], context.allocator)
	error = value_error
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.kind, Exact_Kind.Complex)
	testing.expect_value(t, value.components[1].kind, Exact_Kind.Invalid)
}

// Reference: m3exact_fraction_positive_limit and m3exact_fraction_positive_overflow.
@(test)
exact_decimal_positive_limit_uses_net_exponent :: proc(t: ^testing.T) {
	scratch := context.allocator
	buffer := make([]u8, 65550, scratch)
	defer delete(buffer, scratch)
	for item in ([?]struct {digits: []u8, fraction: u64, exponent: []u8}{
		{[]u8{1, 0}, 1, []u8{6, 5, 5, 3, 7}},
		{[]u8{1, 0, 0}, 2, []u8{6, 5, 5, 3, 8}},
	}) {
		number := literal.Number{kind = .Decimal, base = 10, digits = item.digits, fraction_digits = item.fraction, exponent_digits = item.exponent}
		_, short_error := exact_number(number, true, buffer[:128], scratch)
		testing.expect_value(t, short_error, Error.Too_Small)
		value, error := exact_number(number, true, buffer, scratch)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.kind, Exact_Kind.Rational)
		testing.expect_value(t, len(value.components[0].text), 65538 + int(item.fraction) - 1)
		testing.expect_value(t, value.components[0].text[0], u8('1'))
	}
	invalid := literal.Number{kind = .Decimal, base = 10, digits = []u8{1, 0}, fraction_digits = 1, exponent_digits = []u8{6, 5, 5, 3, 8}}
	_, error := exact_number(invalid, true, buffer, scratch)
	testing.expect_value(t, error, Error.Invalid_Value)
}

// Reference: m3exact_bit_patterns.
@(test)
exact_bit_pattern_float_widths :: proc(t: ^testing.T) {
	buffer: [64]u8
	for digits in ([?][]u8{{3, 12, 0, 0}, {3, 15, 8, 0, 0, 0, 0, 0}, {3, 15, 15, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}}) {
		number := literal.Number{kind = .Bit_Pattern, base = 16, digits = digits}
		value, error := exact_number(number, false, buffer[:], context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.kind, Exact_Kind.Float)
		testing.expect_value(t, value.components[0].float, f64(1))
	}
}

// Reference: m3exact_text.
@(test)
exact_decoded_rune_and_string_values :: proc(t: ^testing.T) {
	buffer: [32]u8
	rune_value, error := exact_rune('λ', buffer[:])
	testing.expect_value(t, error, Error.None)
	equal, equal_error := exact_compare(.Equal, rune_value, exact_test_int("955"), context.allocator)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, true)
	text := exact_string("\x00a")
	equal, equal_error = exact_compare(.Equal, text, exact_string("\x00a"), context.allocator)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, true)
}
