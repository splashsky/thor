package semantic

import "../target"
import big "core:math/big"
import "core:mem"
import "core:testing"

@(private="package")
const_buffer :: struct {
	text: [256]u8,
}

@(test)
decimal_integer_groups_round_trip :: proc(t: ^testing.T) {
	for text in ([?]string{
		"0", "99999999999999999", "999999999999999999", "1000000000000000000",
		"12345678901234567890123456789012345", "999999999999999999999999999999999999",
		"-1000000000000000000000000000000000001",
	}) {
		value, error := parse_int(text, context.allocator)
		if !testing.expect_value(t, error, Error.None) {return}
		defer big.int_destroy(&value)
		expected: big.Int
		defer big.int_destroy(&expected)
		if !testing.expect_value(t, big.atoi(&expected, text, 10), big.Error.None) {return}
		order, compare_error := compare_ints(&value, &expected, context.allocator)
		testing.expect_value(t, compare_error, Error.None)
		testing.expect_value(t, order, 0)
		buffer: [128]u8
		result, emit_error := emit_int(&value, buffer[:], context.allocator)
		testing.expect_value(t, emit_error, Error.None)
		testing.expect_value(t, result, text)
	}
}

@(test)
decimal_large_coefficient_scratch_is_bounded :: proc(t: ^testing.T) {
	digits := [40]u8{1, 2, 3, 4, 5, 6, 7, 8, 9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 2}
	output: [8250]u8
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	value, error := const_rational_from_parts(digits[:], 0, true, []u8{8, 1, 9, 2}, false, output[:], mem.tracking_allocator(&tracker))
	if testing.expect_value(t, error, Error.None) {
		prefix := "308641972530864197253086419725308641973/25"
		testing.expect_value(t, value[:len(prefix)], prefix)
		testing.expect_value(t, len(value), len(prefix) + 8190)
		for digit in value[len(prefix):] {testing.expect_value(t, digit, rune('0'))}
	}
	testing.expectf(t, tracker.peak_memory_allocated <= i64(len(digits)), "scratch peak %d exceeds coefficient digits %d", tracker.peak_memory_allocated, len(digits))
	testing.expect_value(t, tracker.current_memory_allocated, i64(0))
}

@(test)
decimal_large_coefficient_reduction_and_overlap :: proc(t: ^testing.T) {
	for item in ([?]struct {digits, expected: string}{
		{"1208925819614629174706176", "-75557863725914323419136/625"},
		{"9094947017729282379150390625", "-14551915228366851806640625/16"},
		{"9999999999999999999999999999999999999995", "-1999999999999999999999999999999999999999/2000"},
		{"1000000000000000000000000000000000000008", "-125000000000000000000000000000000000001/1250"},
	}) {
		for offset in 0..<3 {
			buffer: [128]u8
			for digit, i in transmute([]u8)item.digits {buffer[i] = digit - '0'}
			value, error := const_rational_from_parts(buffer[:len(item.digits)], 4, false, nil, true, buffer[offset:], context.allocator)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value, item.expected)
		}
		buffer: [128]u8
		for digit, i in transmute([]u8)item.digits {buffer[i] = digit - '0'}
		_, error := const_rational_from_parts(buffer[:len(item.digits)], 4, false, nil, false, buffer[:], mem.nil_allocator())
		testing.expect_value(t, error, Error.Allocation_Failed)
	}
}

@(test)
integers_parse_from_all_bases :: proc(t: ^testing.T) {
	scratch := context.allocator
	buffer: const_buffer
	hex_digits := [4]u8{1, 0, 15, 15}
	hex, hex_error := const_integer_from_parts(16, hex_digits[:], false, buffer.text[:], scratch)
	testing.expect_value(t, hex_error, Error.None)
	testing.expect_value(t, hex, "4351")
	binary_digits := [8]u8{1, 0, 1, 0, 1, 0, 1, 0}
	binary, _ := const_integer_from_parts(2, binary_digits[:], false, buffer.text[:], scratch)
	testing.expect_value(t, binary, "170")
	octal_digits := [3]u8{7, 0, 7}
	octal, _ := const_integer_from_parts(8, octal_digits[:], false, buffer.text[:], scratch)
	testing.expect_value(t, octal, "455")
	negative_digits := [2]u8{4, 2}
	negative, _ := const_integer_from_parts(10, negative_digits[:], true, buffer.text[:], scratch)
	testing.expect_value(t, negative, "-42")
	_, bad_base := const_integer_from_parts(3, binary_digits[:], false, buffer.text[:], scratch)
	testing.expect_value(t, bad_base, Error.Invalid_Value)
	_, bad_digit := const_integer_from_parts(10, hex_digits[:], false, buffer.text[:], scratch)
	testing.expect_value(t, bad_digit, Error.Invalid_Value)
	_, empty := const_integer_from_parts(10, nil, false, buffer.text[:], scratch)
	testing.expect_value(t, empty, Error.Invalid_Value)
}

@(test)
rationals_normalize_exactly :: proc(t: ^testing.T) {
	scratch := context.allocator
	buffer: const_buffer
	quarter, _ := const_rational_from_parts([]u8{1}, 1, false, nil, false, buffer.text[:], scratch)
	testing.expect_value(t, quarter, "1/10")
	sum, _ := const_add("1/10", "1/5", buffer.text[:], scratch)
	testing.expect_value(t, sum, "3/10")
	rational_sum, _ := const_add("1/10", "1/5", buffer.text[:], scratch)
	testing.expect_value(t, rational_sum, "3/10")
	exact, _ := const_add(rational_sum, "0", buffer.text[:], scratch)
	testing.expect_value(t, exact, "3/10")
	whole, _ := const_add("1/2", "1/2", buffer.text[:], scratch)
	testing.expect_value(t, whole, "1")
	zero, _ := const_add("1/2", "-1/2", buffer.text[:], scratch)
	testing.expect_value(t, zero, "0")
	product, _ := const_mul("3/2", "4/3", buffer.text[:], scratch)
	testing.expect_value(t, product, "2")
	quotient, _ := const_div("15/4", "1/2", buffer.text[:], scratch)
	testing.expect_value(t, quotient, "15/2")
	_, divide_by_zero := const_div("1", "0", buffer.text[:], scratch)
	testing.expect_value(t, divide_by_zero, Error.Division_By_Zero)
}

@(test)
decimal_positive_power_preserves_canonical_sign_and_zero :: proc(t: ^testing.T) {
	buffer: [32]u8
	for item in ([?]struct {digits: []u8, negative: bool, expected: string}{
		{[]u8{0, 0, 1, 2}, false, "12000"},
		{[]u8{0, 0, 1, 2}, true, "-12000"},
		{[]u8{0, 0, 0}, true, "0"},
	}) {
		value, error := const_rational_from_parts(item.digits, 0, false, []u8{3}, item.negative, buffer[:], context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, item.expected)
	}
	_, short_error := const_rational_from_parts([]u8{1}, 0, false, []u8{3}, false, buffer[:11], context.allocator)
	testing.expect_value(t, short_error, Error.Too_Small)
}

@(test)
decimal_positive_power_supports_overlapping_output :: proc(t: ^testing.T) {
	buffer: [32]u8
	copy(buffer[:4], []u8{0, 1, 2, 3})
	value, error := const_rational_from_parts(buffer[:4], 0, false, []u8{2}, true, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, "-12300")
	copy(buffer[2:6], []u8{0, 1, 2, 3})
	value, error = const_rational_from_parts(buffer[2:6], 0, false, []u8{2}, false, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, "12300")
	copy(buffer[:4], []u8{0, 1, 2, 3})
	value, error = const_rational_from_parts(buffer[:4], 0, false, []u8{2}, false, buffer[2:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, "12300")
}

@(test)
decimal_negative_power_cancels_trailing_zeroes_without_scratch :: proc(t: ^testing.T) {
	buffer: [32]u8
	for item in ([?]struct {digits: []u8, fraction: u64, negative: bool, expected: string}{
		{[]u8{0, 0, 1, 3, 0}, 4, false, "13/1000"},
		{[]u8{0, 0, 1, 3, 0}, 1, true, "-13"},
		{[]u8{0, 0}, 2, true, "0"},
	}) {
		value, error := const_rational_from_parts(item.digits, item.fraction, false, nil, item.negative, buffer[:], mem.nil_allocator())
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, item.expected)
	}
	copy(buffer[:4], []u8{0, 1, 3, 0})
	value, error := const_rational_from_parts(buffer[:4], 3, false, nil, true, buffer[:], mem.nil_allocator())
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, "-13/100")
	copy(buffer[:4], []u8{0, 1, 3, 0})
	value, error = const_rational_from_parts(buffer[:4], 3, false, nil, false, buffer[2:], mem.nil_allocator())
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, "13/100")
	value, error = const_rational_from_parts([]u8{2, 0}, 2, false, nil, false, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, "1/5")
	_, error = const_rational_from_parts([]u8{1}, 4, false, nil, false, buffer[:12], mem.nil_allocator())
	testing.expect_value(t, error, Error.Too_Small)
}

@(test)
decimal_negative_power_reduces_small_coefficients_without_scratch :: proc(t: ^testing.T) {
	buffer: [96]u8
	for item in ([?]struct {digits: []u8, fraction: u64, expected: string}{
		{[]u8{2}, 1, "1/5"}, {[]u8{5}, 1, "1/2"},
		{[]u8{8}, 1, "4/5"}, {[]u8{2, 5}, 3, "1/40"},
		{[]u8{1, 8, 4, 4, 6, 7, 4, 4, 0, 7, 3, 7, 0, 9, 5, 5, 1, 6, 1, 5}, 1, "3689348814741910323/2"},
	}) {
		value, error := const_rational_from_parts(item.digits, item.fraction, false, nil, false, buffer[:], mem.nil_allocator())
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, item.expected)
	}
	copy(buffer[:3], []u8{2, 5, 0})
	value, error := const_rational_from_parts(buffer[:3], 4, false, nil, true, buffer[:], mem.nil_allocator())
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, "-1/40")
}

@(test)
integer_division_truncates :: proc(t: ^testing.T) {
	scratch := context.allocator
	buffer: const_buffer
	quo, _ := const_quo("7", "2", buffer.text[:], scratch)
	testing.expect_value(t, quo, "3")
	neg_quo, _ := const_quo("-7", "2", buffer.text[:], scratch)
	testing.expect_value(t, neg_quo, "-3")
	rem, _ := const_rem("-17", "5", buffer.text[:], scratch)
	testing.expect_value(t, rem, "-2")
	floor_mod, _ := const_mod("-17", "5", buffer.text[:], scratch)
	testing.expect_value(t, floor_mod, "3")
	_, zero_div := const_quo("1", "0", buffer.text[:], scratch)
	testing.expect_value(t, zero_div, Error.Division_By_Zero)
	_, rational_quo := const_quo("15/2", "2", buffer.text[:], scratch)
	testing.expect_value(t, rational_quo, Error.Invalid_Value)
	_, rational_rem := const_rem("15/2", "2", buffer.text[:], scratch)
	testing.expect_value(t, rational_rem, Error.Invalid_Value)
}

@(test)
shifts_are_arithmetic_with_guarded_counts :: proc(t: ^testing.T) {
	scratch := context.allocator
	buffer: const_buffer
	left, _ := const_shl("1", "200", buffer.text[:], scratch)
	testing.expect_value(t, left, "1606938044258990275541962092341162602522202993782792835301376")
	right, _ := const_shr("-8", "1", buffer.text[:], scratch)
	testing.expect_value(t, right, "-4")
	for item in ([?]struct {value, count, expected: string}{
		{"-1", "0", "-1"},
		{"-1", "1", "-1"},
		{"-1", "4", "-1"},
		{"-8", "3", "-1"},
		{"-8", "4", "-1"},
		{"-9", "3", "-2"},
		{"-9", "4", "-1"},
		{"0", "4", "0"},
		{"8", "4", "0"},
		{"-123456789012345678901234567890", "200", "-1"},
	}) {
		shifted, error := const_shr(item.value, item.count, buffer.text[:], scratch)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, shifted, item.expected)
	}
	_, negative_shift := const_shl("1", "-1", buffer.text[:], scratch)
	testing.expect_value(t, negative_shift, Error.Negative_Shift)
	_, huge_shift := const_shl("1", "99999999999999999999999", buffer.text[:], scratch)
	testing.expect_value(t, huge_shift, Error.Invalid_Value)
	_, rational_shift := const_shl("3/2", "1", buffer.text[:], scratch)
	testing.expect_value(t, rational_shift, Error.Invalid_Value)
}

@(test)
comparisons_are_exact_across_kinds :: proc(t: ^testing.T) {
	scratch := context.allocator
	// One live value per buffer: every call overwrites its output.
	a: const_buffer
	b: const_buffer
	c: const_buffer
	d: const_buffer
	tenth, _ := const_rational_from_parts([]u8{1}, 1, false, nil, false, a.text[:], scratch)
	fifth, _ := const_rational_from_parts([]u8{2}, 1, false, nil, false, b.text[:], scratch)
	three_tenths, _ := const_add(tenth, fifth, c.text[:], scratch)
	three, _ := const_rational_from_parts([]u8{3}, 1, false, nil, false, d.text[:], scratch)
	ordering, _ := const_cmp(three_tenths, three, scratch)
	testing.expect_value(t, ordering, 0)
	less, _ := const_cmp("2", "3/2", scratch)
	testing.expect_value(t, less, 1)
	greater, _ := const_cmp("-5", "-4", scratch)
	testing.expect_value(t, greater, -1)
}

@(test)
conversions_fail_closed_on_range :: proc(t: ^testing.T) {
	scratch := context.allocator
	description := target.windows_amd64()
	fits, fits_error := const_to_integer("255", false, 8, description, scratch)
	testing.expect_value(t, fits_error, Error.None)
	testing.expect_value(t, fits, u64(255))
	_, too_big := const_to_integer("256", false, 8, description, scratch)
	testing.expect_value(t, too_big, Error.Overflow)
	neg, neg_error := const_to_integer("-17", true, 64, description, scratch)
	testing.expect_value(t, neg_error, Error.None)
	testing.expect_value(t, neg, u64(18446744073709551599))
	_, neg_unsigned := const_to_integer("-1", false, 8, description, scratch)
	testing.expect_value(t, neg_unsigned, Error.Overflow)
	_, truncates := const_to_integer("39/10", true, 64, description, scratch)
	testing.expect_value(t, truncates, Error.Truncates)
	half_up, half_up_error := const_to_integer("4/2", true, 64, description, scratch)
	testing.expect_value(t, half_up_error, Error.None)
	testing.expect_value(t, half_up, u64(2))
	tenths, tenths_error := const_to_integer("20/10", false, 64, description, scratch)
	testing.expect_value(t, tenths_error, Error.None)
	testing.expect_value(t, tenths, u64(2))
	neg_tenths, neg_tenths_error := const_to_integer("-20/10", true, 64, description, scratch)
	testing.expect_value(t, neg_tenths_error, Error.None)
	testing.expect_value(t, neg_tenths, u64(18446744073709551614))
	whole_digits: [64]u8
	whole_text, whole_error := const_whole_text("90/10", whole_digits[:], scratch)
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, whole_text, "9")
	render_buffer: [64]u8
	rendered, _ := const_render_truncation("39/10", render_buffer[:])
	testing.expect_value(t, rendered, "39.0/10")
	whole_rendered, _ := const_render_truncation("3/1", render_buffer[:])
	testing.expect_value(t, whole_rendered, "3")
	paired, paired_ok := const_unit_pair("1500", scratch)
	testing.expect_value(t, paired_ok, true)
	testing.expect_value(t, paired, "1500/1")
	delete(paired, scratch)
	_, bad_target := const_to_integer("1", true, 0, target.Description{}, scratch)
	testing.expect_value(t, bad_target, Error.Invalid_Kind)
}

@(test)
conversions_distinguish_machine_integer_and_pointer_width :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	description.layout.int_size = 4
	_, int_error := const_to_integer("4294967296", false, 0, description, context.allocator)
	pointer_value, pointer_error := const_to_integer("4294967296", false, UINTPTR_BITS, description, context.allocator)
	testing.expect_value(t, int_error, Error.Overflow)
	testing.expect_value(t, pointer_error, Error.None)
	testing.expect_value(t, pointer_value, u64(4294967296))
}

@(test)
float_conversion_rounds_to_even :: proc(t: ^testing.T) {
	scratch := context.allocator
	halfway, halfway_error := const_to_float("16777217", 32, scratch)
	testing.expect_value(t, halfway_error, Error.None)
	testing.expect_value(t, halfway, u64(0x4b800000))
	tenth, _ := const_to_float("1/10", 64, scratch)
	testing.expect_value(t, tenth, u64(0x3fb999999999999a))
	_, overflow := const_to_float("1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000", 64, scratch)
	testing.expect_value(t, overflow, Error.Overflow)
	underflow, underflow_error := const_to_float("1/100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000", 64, scratch)
	testing.expect_value(t, underflow_error, Error.None)
	testing.expect_value(t, underflow, u64(0))
	subnormal, _ := const_to_float("1/100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000", 64, scratch)
	testing.expect(t, subnormal != 0, "subnormals survive conversion")
}

@(test)
artifact_records_canonical_constants :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, integer_error := artifact_constant_integer(artifact, 0, "42")
	testing.expect_value(t, integer_error, Error.None)
	rational, rational_error := artifact_constant_rational(artifact, 0, "39/10")
	testing.expect_value(t, rational_error, Error.None)
	_, bits_error := artifact_constant_bits(artifact, 0, 32, 0)
	testing.expect_value(t, bits_error, Error.Invalid_Type)
	if integer == 0 || rational == 0 {
		return
	}
	integer_text, _ := constant_text(artifact, integer)
	testing.expect_value(t, integer_text, "42")
	rational_text, _ := constant_text(artifact, rational)
	testing.expect_value(t, rational_text, "39/10")
	_, leading_zero := artifact_constant_integer(artifact, 0, "007")
	testing.expect_value(t, leading_zero, Error.Invalid_Value)
	_, negative_zero := artifact_constant_integer(artifact, 0, "-0")
	testing.expect_value(t, negative_zero, Error.Invalid_Value)
	// Whole-valued decimal literals record with a unit denominator so
	// their float domain survives; zero takes the same shape while
	// every other zero numerator stays invalid.
	unit_denominator, unit_error := artifact_constant_rational(artifact, 0, "3/1")
	testing.expect_value(t, unit_error, Error.None)
	testing.expect(t, unit_denominator != 0, "unit denominators record")
	zero_unit, zero_unit_error := artifact_constant_rational(artifact, 0, "0/1")
	testing.expect_value(t, zero_unit_error, Error.None)
	testing.expect(t, zero_unit != 0, "zero unit denominators record")
	_, zero_denominator := artifact_constant_rational(artifact, 0, "3/0")
	testing.expect_value(t, zero_denominator, Error.Invalid_Value)
	_, zero_numerator := artifact_constant_rational(artifact, 0, "0/5")
	testing.expect_value(t, zero_numerator, Error.Invalid_Value)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
