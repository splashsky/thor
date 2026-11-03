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
