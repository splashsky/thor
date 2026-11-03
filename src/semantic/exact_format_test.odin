package semantic

import "core:testing"

// Reference: m3exact_format_float, m3exact_format_infinity, m3exact_truncation.
@(test)
exact_diagnostic_numeric_formatting :: proc(t: ^testing.T) {
	buffer: [512]u8
	scratch := context.allocator
	value := Exact_Value{kind = .Float, components = {Exact_Scalar{kind = .Float, float = exact_bit_float(64, 0x3fb999999999999a)}, {}, {}, {}}}
	text, error := exact_format(value, 36, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "0.10000000000000000")
	value.components[0].float = exact_bit_float(64, 0x3fd5555555555555)
	text, error = exact_format(value, 36, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "0.33333333333333332")
	value.components[0].float = exact_bit_float(32, 0x3f80068e)
	text, error = exact_format(value, 36, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "1.00020003318786621")
	value.components[0].float = exact_bit_float(64, 0x7ff0000000000000)
	text, error = exact_format(value, 36, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, len(text), 343)
	if len(text) == 343 {
		testing.expect_value(t, text[19], u8('.'))
		testing.expect_value(t, text[:19], "9223372036854775808")
		for i in 0..<17 {
			testing.expect_value(t, text[20 + i * 19:20 + (i + 1) * 19], "9223372036854775808")
		}
	}
	rational := Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "39/10"}, {}, {}, {}}}
	text, error = exact_format(rational, 36, buffer[:], scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "39.0/10")
}

// Reference: m3exact_format_string and m3exact_format_string_long.
@(test)
exact_diagnostic_string_formatting :: proc(t: ^testing.T) {
	buffer: [256]u8
	text, error := exact_format(exact_string("a\n\x00λ\xff\""), 36, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "\"a\\x0a\\u000a\\x00\\u0000\\u03bb\\xff\\\"\"")
	text, error = exact_format(exact_string("abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMN"), 36, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "\"abcdef\"..38 chars..\"IJKLMN\"")
}

// Reference: m3exact_format_complex and m3exact_format_quaternion.
@(test)
exact_diagnostic_composite_formatting :: proc(t: ^testing.T) {
	buffer: [512]u8
	magnitude := "10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"
	half := Exact_Scalar{kind = .Rational, text = "1/2"}
	large := Exact_Scalar{kind = .Integer, text = magnitude}
	complex_value := Exact_Value{kind = .Complex, components = {half, large, {}, {}}}
	text, error := exact_format(complex_value, 36, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "0.50000000000000000+10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000i")
	zero := Exact_Scalar{kind = .Integer, text = "0"}
	quaternion := Exact_Value{kind = .Quaternion, components = {zero, zero, large, zero}}
	text, error = exact_format(quaternion, 36, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "0+0i+10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000j+0k")
}
