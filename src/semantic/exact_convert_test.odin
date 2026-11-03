package semantic

import "core:testing"

// Reference: m3exact_conversions, m3exact_u128_overflow, and m3exact_truncation.
@(test)
exact_integer_conversion_bounds_and_truncation :: proc(t: ^testing.T) {
	buffer: [128]u8
	scratch := context.allocator
	i128 := Exact_Type{kind = .Int, size_bytes = 16, signed = true}
	u128 := Exact_Type{kind = .Uint, size_bytes = 16}
	minimum := "-170141183460469231731687303715884105728"
	value, error := exact_convert(exact_test_int(minimum), i128, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.components[0].text, minimum)
	maximum := "340282366920938463463374607431768211455"
	value, error = exact_convert(exact_test_int(maximum), u128, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.components[0].text, maximum)
	_, error = exact_convert(exact_test_int("340282366920938463463374607431768211456"), u128, buffer[:], scratch)
	testing.expect_value(t, error, Error.Overflow)
	fraction := Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "39/10"}, {}, {}, {}}}
	_, error = exact_convert(fraction, i128, buffer[:], scratch)
	testing.expect_value(t, error, Error.Truncates)
}

// Reference: m3exact_conversions.
@(test)
exact_float_conversion_rounding_paths :: proc(t: ^testing.T) {
	scratch := context.allocator
	wide, wide_error := exact_convert(exact_test_int("9007199254740995"), {kind = .Float, size_bytes = 8}, nil, scratch)
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide.components[0].float, f64(9007199254740996))
	narrow, narrow_error := exact_convert(exact_test_int("18014399583223809"), {kind = .Float, size_bytes = 4}, nil, scratch)
	testing.expect_value(t, narrow_error, Error.None)
	testing.expect_value(t, narrow.components[0].float, f64(18014398509481984))
	fraction := Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "5001/5000"}, {}, {}, {}}}
	half, half_error := exact_convert(fraction, {kind = .Float, size_bytes = 2}, nil, scratch)
	testing.expect_value(t, half_error, Error.None)
	testing.expect_value(t, half.components[0].float, f64(1))
	pattern := Exact_Value{kind = .Float, components = {Exact_Scalar{kind = .Float, float = exact_bit_float(32, 0x3f80068e)}, {}, {}, {}}}
	pattern_half, pattern_error := exact_convert(pattern, {kind = .Float, size_bytes = 2}, nil, scratch)
	testing.expect_value(t, pattern_error, Error.None)
	testing.expect(t, pattern_half.components[0].float != half.components[0].float)
	components := Exact_Value{kind = .Complex, components = {Exact_Scalar{kind = .Integer, text = "0"}, pattern.components[0], {}, {}}}
	complex_value, complex_error := exact_convert(components, {kind = .Complex, size_bytes = 4}, nil, scratch)
	testing.expect_value(t, complex_error, Error.None)
	testing.expect_value(t, complex_value.components[1].float, pattern.components[0].float)
}
