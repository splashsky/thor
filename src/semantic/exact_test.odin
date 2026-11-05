package semantic

import "core:testing"

import "../literal"
import big "core:math/big"
import "core:mem"

@(test)
exact_integer_output_scratch_is_bounded :: proc(t: ^testing.T) {
	digits: [400]u8
	for &digit in digits {digit = '9'}
	number, number_error := parse_int(string(digits[:]), context.allocator)
	if !testing.expect_value(t, number_error, Error.None) {return}
	defer big.int_destroy(&number)
	baseline: mem.Tracking_Allocator
	mem.tracking_allocator_init(&baseline, context.allocator)
	defer mem.tracking_allocator_destroy(&baseline)
	{
		scratch := mem.tracking_allocator(&baseline)
		context.allocator = scratch
		work, step: big.Int
		defer big.int_destroy(&work)
		defer big.int_destroy(&step)
		testing.expect_value(t, big.int_copy(&work, &number, false, scratch), big.Error.None)
		testing.expect_value(t, big.int_copy(&step, &work, false, scratch), big.Error.None)
		_, division_error := big.int_divmod_digit(&work, &step, big.DIGIT(1000000000), scratch)
		testing.expect_value(t, division_error, big.Error.None)
	}
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	output: [401]u8
	_, short_error := emit_int(&number, output[:1], mem.tracking_allocator(&tracker))
	testing.expect_value(t, short_error, Error.Too_Small)
	testing.expectf(t, tracker.peak_memory_allocated <= baseline.peak_memory_allocated,
		"short output allocated %d scratch bytes; one division needs %d",
		tracker.peak_memory_allocated, baseline.peak_memory_allocated)
	testing.expect_value(t, tracker.current_memory_allocated, i64(0))
	text, error := emit_int(&number, output[:400], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, string(digits[:]))
	for expected in ([?]string{"0", "999999999", "1000000000", "-1000000001", "-1000000000000000000"}) {
		value, value_error := parse_int(expected, context.allocator)
		if !testing.expect_value(t, value_error, Error.None) {continue}
		_, too_small := emit_int(&value, output[:len(expected) - 1], context.allocator)
		testing.expect_value(t, too_small, Error.Too_Small)
		actual, actual_error := emit_int(&value, output[:len(expected)], context.allocator)
		testing.expect_value(t, actual_error, Error.None)
		testing.expect_value(t, actual, expected)
		big.int_destroy(&value)
	}
}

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
	buffer: [32]u8
	for axis in ([?]literal.Imaginary_Axis{.I, .J, .K}) {
		invalid, conversion_error := exact_number({kind = .Invalid_Imaginary_Magnitude, imaginary = axis}, false, buffer[:], scratch)
		testing.expect_value(t, conversion_error, Error.None)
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
	_, invalid_axis := exact_number({kind = .Invalid_Imaginary_Magnitude}, false, buffer[:], scratch)
	testing.expect_value(t, invalid_axis, Error.Invalid_Value)
	_, invalid_parts := exact_number({kind = .Invalid_Imaginary_Magnitude, imaginary = .I, digits = []u8{1}}, false, buffer[:], scratch)
	testing.expect_value(t, invalid_parts, Error.Invalid_Value)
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

// Reference: m3exact_negative_boundary and m3exact_negative_overflow.
@(test)
exact_decimal_negative_limit_preserves_exactness :: proc(t: ^testing.T) {
	buffer := make([]u8, 65550, context.allocator)
	defer delete(buffer, context.allocator)
	number := literal.Number{kind = .Decimal, base = 10, digits = []u8{1}, exponent_negative = true, exponent_digits = []u8{6, 5, 5, 3, 6}}
	value, error := exact_number(number, false, buffer, mem.nil_allocator())
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.kind, Exact_Kind.Rational)
	text := value.components[0].text
	testing.expect_value(t, len(text), 65539)
	testing.expect_value(t, text[:3], "1/1")
	for i in 3..<len(text) {testing.expect_value(t, text[i], u8('0'))}
}

// Reference: m3exact_negative_boundary.
@(test)
exact_decimal_negative_limit_reduces_even_coefficient :: proc(t: ^testing.T) {
	buffer := make([]u8, 65550, context.allocator)
	defer delete(buffer, context.allocator)
	for item in ([?]struct {digits: []u8, prefix: string}{
		{[]u8{2}, "1/5"}, {[]u8{5}, "1/2"}, {[]u8{1, 2}, "3/25"},
	}) {
		number := literal.Number{kind = .Decimal, base = 10, digits = item.digits, exponent_negative = true, exponent_digits = []u8{6, 5, 5, 3, 6}}
		value, error := exact_number(number, false, buffer, mem.nil_allocator())
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.kind, Exact_Kind.Rational)
		text := value.components[0].text
		testing.expect_value(t, len(text), 65538)
		testing.expect_value(t, text[:len(item.prefix)], item.prefix)
		for i in len(item.prefix)..<len(text) {testing.expect_value(t, text[i], u8('0'))}
	}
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

// Reference: m3exact_string16_units and m3exact_string16_invalid_utf8.
@(test)
exact_string16_conversion_and_units :: proc(t: ^testing.T) {
	scratch := context.allocator
	buffer: [32]u8
	destination := Exact_Type{kind = .String16}
	input := exact_string("A\U0001f600B")
	_, short_error := exact_convert(input, destination, buffer[:7], scratch)
	testing.expect_value(t, short_error, Error.Too_Small)
	value, error := exact_convert(input, destination, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.kind, Exact_Kind.String16)
	count, count_error := exact_string16_len(value)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 4)
	for expected, i in ([?]u16{65, 0xd83d, 0xde00, 66}) {
		unit, unit_error := exact_string16_index(value, i)
		testing.expect_value(t, unit_error, Error.None)
		testing.expect_value(t, unit, expected)
	}
	_, range_error := exact_string16_index(value, 4)
	testing.expect_value(t, range_error, Error.Invalid_Value)
	index_buffer: [8]u8
	surrogate, surrogate_error := exact_string16_index_value(value, 1, index_buffer[:])
	testing.expect_value(t, surrogate_error, Error.None)
	testing.expect_value(t, surrogate.kind, Exact_Kind.Integer)
	testing.expect_value(t, surrogate.components[0].text, "55357")
	_, index_short_error := exact_string16_index_value(value, 1, index_buffer[:4])
	testing.expect_value(t, index_short_error, Error.Too_Small)
	for malformed in ([?]string{"a\xffb", "a\xc0\x80b", "a\xed\xa0\x80b", "a\xe2\x82"}) {
		empty, empty_error := exact_convert(exact_string(malformed), destination, nil, scratch)
		testing.expect_value(t, empty_error, Error.None)
		testing.expect_value(t, empty.string16_null, true)
		length, length_error := exact_string16_len(empty)
		testing.expect_value(t, length_error, Error.None)
		testing.expect_value(t, length, 0)
	}
	replacement, replacement_error := exact_convert(exact_string("\xef\xbf\xbd"), destination, buffer[:], scratch)
	testing.expect_value(t, replacement_error, Error.None)
	unit, unit_error := exact_string16_index(replacement, 0)
	testing.expect_value(t, unit_error, Error.None)
	testing.expect_value(t, unit, u16(0xfffd))
	nul, nul_error := exact_convert(exact_string("a\x00b"), destination, buffer[:], scratch)
	testing.expect_value(t, nul_error, Error.None)
	count, count_error = exact_string16_len(nul)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 3)
	unit, unit_error = exact_string16_index(nul, 1)
	testing.expect_value(t, unit_error, Error.None)
	testing.expect_value(t, unit, u16(0))
}

// Reference: m3exact_string16_units, m3exact_string16_order and m3exact_string16_bad_conversion.
@(test)
exact_string16_operations_and_empty_identity :: proc(t: ^testing.T) {
	scratch := context.allocator
	first_buffer, second_buffer, joined_buffer: [32]u8
	destination := Exact_Type{kind = .String16}
	first, first_error := exact_convert(exact_string("\u0100"), destination, first_buffer[:], scratch)
	second, second_error := exact_convert(exact_string("\u00ff"), destination, second_buffer[:], scratch)
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	less, less_error := exact_compare(.Less, first, second, scratch)
	testing.expect_value(t, less_error, Error.None)
	testing.expect_value(t, less, true)
	joined, joined_error := exact_binary(.Add, first, second, {}, joined_buffer[:], scratch)
	testing.expect_value(t, joined_error, Error.None)
	length, length_error := exact_string16_len(joined)
	testing.expect_value(t, length_error, Error.None)
	testing.expect_value(t, length, 2)
	part, part_error := exact_string16_slice(joined, 1, 2)
	testing.expect_value(t, part_error, Error.None)
	equal, equal_error := exact_compare(.Equal, part, second, scratch)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, true)
	empty, empty_error := exact_convert(exact_string(""), destination, nil, scratch)
	testing.expect_value(t, empty_error, Error.None)
	empty_slice, slice_error := exact_string16_slice(first, 1, 1)
	testing.expect_value(t, slice_error, Error.None)
	equal, equal_error = exact_compare(.Equal, empty, empty_slice, scratch)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, true)
	less, less_error = exact_compare(.Less, empty, empty_slice, scratch)
	testing.expect_value(t, less_error, Error.None)
	testing.expect_value(t, less, true)
	empty_joined, empty_join_error := exact_binary(.Add, empty, empty, {}, nil, scratch)
	testing.expect_value(t, empty_join_error, Error.None)
	testing.expect_value(t, empty_joined.string16_null, true)
	_, bad_type := exact_convert(exact_test_int("1"), destination, nil, scratch)
	testing.expect_value(t, bad_type, Error.Invalid_Value)
	_, bad_operation := exact_binary(.Sub, first, second, {}, nil, scratch)
	testing.expect_value(t, bad_operation, Error.Invalid_Value)
}

// Reference: m3exact_string16_format.
@(test)
exact_string16_format_and_string_conversion :: proc(t: ^testing.T) {
	scratch := context.allocator
	encoded, output: [64]u8
	value, error := exact_convert(exact_string("A\U0001f600\u03bb\n"), {kind = .String16}, encoded[:], scratch)
	testing.expect_value(t, error, Error.None)
	text, format_error := exact_format(value, 36, output[:], scratch)
	testing.expect_value(t, format_error, Error.None)
	testing.expect_value(t, text, "\"A\\U0001f600\\u03bb\\x0a\\u000a\"")
	part, part_error := exact_string16_slice(value, 1, 2)
	testing.expect_value(t, part_error, Error.None)
	text, format_error = exact_format(part, 36, output[:], scratch)
	testing.expect_value(t, format_error, Error.None)
	testing.expect_value(t, text, "\"\\ud83d\"")
	_, conversion_error := exact_convert(value, {kind = .String}, output[:], scratch)
	testing.expect_value(t, conversion_error, Error.Invalid_Value)
}
