package literal

import "../source"
import "../lexer"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(private="package")
expect_digits :: proc(t: ^testing.T, got, expected: []u8) {
	if !testing.expect_value(t, len(got), len(expected)) {
		return
	}
	for value, i in got {
		testing.expect_value(t, value, expected[i])
	}
}

@(private="package")
check_number :: proc(t: ^testing.T, text: string, base: u8, kind: Number_Kind, digits: []u8, fraction: u64 = 0, exponent: []u8 = nil, negative := false, axis: Imaginary_Axis = .None) {
	snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	tokens: [8]lexer.Token
	messages: [8]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, tokens[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) || !testing.expect(t, !lexical.has_errors) {
		return
	}
	testing.expect_value(t, lexical.token_count, 2)
	buffer: [2048]u8
	for &b in buffer {
		b = 0xa5
	}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required, measure_error := measure_number(snapshot, tokens[0])
	result, error := decode_number(snapshot, tokens[0], buffer[:])
	context.allocator = previous
	testing.expect_value(t, measure_error, Error.None)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.byte_count, len(digits) + len(exponent))
	testing.expect_value(t, result.byte_count, required.byte_count)
	testing.expect_value(t, result.number.base, base)
	testing.expect_value(t, result.number.kind, kind)
	testing.expect_value(t, result.number.fraction_digits, fraction)
	testing.expect_value(t, result.number.exponent_negative, negative)
	testing.expect_value(t, result.number.imaginary, axis)
	expect_digits(t, result.number.digits, digits)
	expect_digits(t, result.number.exponent_digits, exponent)
	testing.expect(t, raw_data(result.number.digits) == raw_data(buffer[:]))
	for b in buffer[result.byte_count:] {
		testing.expect_value(t, b, u8(0xa5))
	}
}

@(test)
based_integers_and_bit_patterns_retain_exact_digits :: proc(t: ^testing.T) {
	hex := [?]u8{15, 15}
	check_number(t, "0x_fF_", 16, .Integer, hex[:])
	dozenal := [?]u8{10, 11}
	check_number(t, "0zAB", 12, .Integer, dozenal[:])
	binary := [?]u8{1, 0, 1, 0}
	check_number(t, "0b1010", 2, .Integer, binary[:])
	pattern := [?]u8{3, 15, 8, 0, 0, 0, 0, 0}
	check_number(t, "0h3f800000", 16, .Bit_Pattern, pattern[:])
}

@(test)
decimal_scales_and_imaginary_axes_remain_target_independent :: proc(t: ^testing.T) {
	digits := [?]u8{1, 2, 3, 4, 5}
	exponent := [?]u8{6, 7}
	check_number(t, "12_3.4_5e-6_7i", 10, .Decimal, digits[:], 2, exponent[:], true, .I)
	five := [?]u8{5}
	check_number(t, ".5", 10, .Decimal, five[:], 1)
	one := [?]u8{1}
	check_number(t, "1.", 10, .Decimal, one[:])
	two := [?]u8{2}
	check_number(t, "1e_2", 10, .Decimal, one[:], exponent = two[:])
	check_number(t, "2j", 10, .Integer, two[:], axis = .J)
	three := [?]u8{3}
	check_number(t, "3k", 10, .Integer, three[:], axis = .K)
}

// Reference: m3compose_imaginary_magnitude and m3compose_imaginary_magnitude_wrapped.
@(test)
invalid_imaginary_magnitudes_preserve_axis_and_output :: proc(t: ^testing.T) {
	for item in ([?]struct {text: string, axis: Imaginary_Axis}{
		{"1e+i", .I}, {"1e-j", .J}, {"1.2e+k", .K}, {"1e_i", .I},
	}) {
		snapshot, creation_error := source.create_snapshot(1, "input", item.text, context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {return}
		tokens: [8]lexer.Token
		messages: [8]diagnostic.Message
		lexical, lex_error := lexer.scan(snapshot, tokens[:], messages[:])
		if !testing.expect(t, lex_error == .None && !lexical.has_errors && tokens[0].kind == .Imaginary) {
			source.destroy_snapshot(&snapshot)
			return
		}
		buffer := [?]u8{11, 22, 33, 44}
		measured, measure_error := measure_number(snapshot, tokens[0])
		decoded, decode_error := decode_number(snapshot, tokens[0], buffer[:])
		testing.expect(t, measure_error == .None && decode_error == .None && !measured.has_errors && !decoded.has_errors)
		testing.expect_value(t, decoded.number.kind, Number_Kind.Invalid_Imaginary_Magnitude)
		testing.expect_value(t, decoded.number.imaginary, item.axis)
		testing.expect_value(t, decoded.byte_count, 0)
		testing.expect_value(t, len(decoded.number.digits) + len(decoded.number.exponent_digits), 0)
		testing.expect_value(t, buffer, ([4]u8{11, 22, 33, 44}))
		source.destroy_snapshot(&snapshot)
	}
	one := [?]u8{1}
	check_number(t, "1e+1i", 10, .Decimal, one[:], exponent = one[:], axis = .I)
}

@(test)
large_coefficients_and_exponents_do_not_pass_through_host_numbers :: proc(t: ^testing.T) {
	text: [513]u8
	expected: [513]u8
	for &c in text {
		c = '0'
	}
	text[0], text[512] = '1', '9'
	expected[0], expected[512] = 1, 9
	check_number(t, string(text[:]), 10, .Integer, expected[:])
	large_exponent: [503]u8
	large_exponent[0], large_exponent[1], large_exponent[2] = '1', 'e', '-'
	exponent_digits: [500]u8
	for i in 0..<500 {
		large_exponent[i + 3] = '9'
		exponent_digits[i] = 9
	}
	one := [?]u8{1}
	check_number(t, string(large_exponent[:]), 10, .Decimal, one[:], exponent = exponent_digits[:], negative = true)
}

@(test)
invalid_numeric_values_have_diagnostics_without_partial_digits :: proc(t: ^testing.T) {
	for text in ([?]string{"0b2", "0o8", "0zC", "0dF", "0x__", "1e", "1e_", "1e+a"}) {
		snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {
			return
		}
		tokens: [8]lexer.Token
		messages: [8]diagnostic.Message
		lexical, _ := lexer.scan(snapshot, tokens[:], messages[:])
		testing.expect(t, !lexical.has_errors)
		buffer := [?]u8{11, 22, 33, 44}
		result, error := decode_number(snapshot, tokens[0], buffer[:])
		testing.expect_value(t, error, Error.None)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, result.diagnostic.code, "LIT001")
		testing.expect_value(t, result.diagnostic.message, "Syntax Error: Invalid integer literal")
		testing.expect_value(t, result.diagnostic.primary.start, u64(0))
		testing.expect_value(t, result.diagnostic.primary.end, u64(0))
		testing.expect(t, diagnostic.validate(result.diagnostic))
		testing.expect_value(t, len(result.number.digits), 0)
		testing.expect_value(t, buffer, ([4]u8{11, 22, 33, 44}))
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
invalid_float_values_use_float_wording_for_fraction_or_negative_exponent :: proc(t: ^testing.T) {
	for text in ([?]string{"1.2e+", "1e-_"}) {
		snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {return}
		tokens: [8]lexer.Token
		messages: [8]diagnostic.Message
		_, lexical_error := lexer.scan(snapshot, tokens[:], messages[:])
		if testing.expect_value(t, lexical_error, lexer.Error.None) {
			result, error := measure_number(snapshot, tokens[0])
			testing.expect_value(t, error, Error.None)
			testing.expect(t, result.has_errors)
			testing.expect_value(t, result.diagnostic.message, "Syntax Error: Invalid float literal")
			testing.expect_value(t, result.diagnostic.primary.start, u64(0))
			testing.expect_value(t, result.diagnostic.primary.end, u64(0))
		}
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
numeric_buffer_shortages_do_not_expose_partial_values :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "123", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	token := lexer.Token{kind = .Integer, span = source.Span{1, 0, 3}}
	buffer := [?]u8{11, 22}
	result, error := decode_number(snapshot, token, buffer[:])
	testing.expect_value(t, error, Error.Insufficient_Buffer)
	testing.expect_value(t, result.byte_count, 3)
	testing.expect_value(t, len(result.number.digits), 0)
	token.span.file = 2
	_, wrong_file := decode_number(snapshot, token, buffer[:])
	testing.expect_value(t, wrong_file, Error.Invalid_Token)
	testing.expect_value(t, buffer, ([2]u8{11, 22}))
}
