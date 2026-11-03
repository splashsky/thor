package literal

import "../source"
import "../lexer"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(private="package")
check_text :: proc(t: ^testing.T, text, expected: string, scalar: rune = 0) {
	snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	tokens: [16]lexer.Token
	messages: [16]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, tokens[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) || !testing.expect(t, !lexical.has_errors) {
		return
	}
	output: [1024]u8
	for &b in output {
		b = 0xa5
	}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required, measure_error := measure_text(snapshot, tokens[0])
	result, error := decode_text(snapshot, tokens[0], output[:])
	context.allocator = previous
	testing.expect_value(t, measure_error, Error.None)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, required.byte_count, len(expected))
	testing.expect_value(t, result.byte_count, len(expected))
	testing.expect_value(t, result.rune_value, scalar)
	testing.expect_value(t, string(output[:result.byte_count]), expected)
	for b in output[result.byte_count:] {
		testing.expect_value(t, b, u8(0xa5))
	}
}

@(test)
quoted_strings_distinguish_byte_escapes_and_unicode :: proc(t: ^testing.T) {
	check_text(t, "\"\\a\\b\\e\\f\\n\\r\\t\\v\\\\\\'\\\"\"", "\a\b\x1b\f\n\r\t\v\\\'\"")
	check_text(t, "\"\\xFF\\377\\000\\u03BB\\U0001F642\"", "\xff\xff\x00λ🙂")
	check_text(t, "\"\\uD800\"", "\ufffd")
	check_text(t, "\"a\rb\"", "a\rb")
	check_text(t, "\"\"", "")
}

@(test)
runes_decode_to_scalar_values_and_utf8 :: proc(t: ^testing.T) {
	check_text(t, "'λ'", "λ", 'λ')
	check_text(t, "'\\xFF'", "ÿ", 255)
	check_text(t, "'\\uD800'", "\ufffd", 65533)
	check_text(t, "'\\U0010FFFF'", "\U0010ffff", 1114111)
}

@(test)
raw_and_multiline_strings_apply_distinct_carriage_return_rules :: proc(t: ^testing.T) {
	check_text(t, "`a\rb\r\nc`", "ab\nc")
	check_text(t, "\"\"\"abc\"\"\"", "abc")
	check_text(t, "\"\"\"a\\nb\"\"\"", "a\nb")
	check_text(t, "\"\"\"a\rb\"\"\"", "ab")
	check_text(t, "\"\"\"\"\"\"", "")
	check_text(t, "```a\\nb```", "a\\nb")
	check_text(t, "```a\rb```", "ab")
	check_text(t, "\"\"\"\n  a\n  b\n  \"\"\"", "a\nb")
	check_text(t, "\"\"\"\r\n  a\r\n  b\r\n  \"\"\"", "a\nb")
	check_text(t, "\"\"\"\r \t\r\nx\n\"\"\"", "x")
	check_text(t, "```\r\n  a\rb\r\n  ```", "a\rb")
	check_text(t, "```\n  a\\n\n  ```", "a\\n")
	check_text(t, "\"\"\"\n  a\\n\n  \"\"\"", "a\n")
}

@(test)
multiline_delimiter_findings_identify_content_positions :: proc(t: ^testing.T) {
	Example :: struct {text, code, message: string, offset: u64}
	examples := [?]Example{
		{"\"\"\"  abc\n\"\"\"", "LIT004", "Syntax Error: A multi-line string literal must begin on the line after the opening delimiter", 5},
		{"```  abc\n```", "LIT004", "Syntax Error: A multi-line string literal must begin on the line after the opening delimiter", 5},
		{"\"\"\"\n  abc\"\"\"", "LIT005", "Syntax Error: The closing delimiter of a multi-line string literal must be on its own line", 6},
		{"```\n  abc```", "LIT005", "Syntax Error: The closing delimiter of a multi-line string literal must be on its own line", 6},
	}
	for example in examples {
		snapshot, creation_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {return}
		tokens: [8]lexer.Token
		messages: [8]diagnostic.Message
		lexical, lexical_error := lexer.scan(snapshot, tokens[:], messages[:])
		if !testing.expect_value(t, lexical_error, lexer.Error.None) || !testing.expect(t, !lexical.has_errors) {
			source.destroy_snapshot(&snapshot)
			return
		}
		measured, measure_error := measure_text(snapshot, tokens[0])
		output := [?]u8{11, 22, 33}
		decoded, decode_error := decode_text(snapshot, tokens[0], output[:])
		testing.expect_value(t, measure_error, Error.None)
		testing.expect_value(t, decode_error, Error.None)
		testing.expect(t, measured.has_errors && decoded.has_errors)
		testing.expect_value(t, decoded.diagnostic.code, example.code)
		testing.expect_value(t, decoded.diagnostic.message, example.message)
		testing.expect_value(t, decoded.diagnostic.primary, source.Span{1, example.offset, example.offset})
		testing.expect_value(t, measured.diagnostic.primary, decoded.diagnostic.primary)
		testing.expect_value(t, output, ([3]u8{11, 22, 33}))
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
multiline_indentation_uses_exact_prefixes_and_empty_lines :: proc(t: ^testing.T) {
	check_text(t, "\"\"\"\n\tfoo\n\t\"\"\"", "foo")
	check_text(t, "\"\"\"\n    \n  x\n  \"\"\"", "\nx")
	check_text(t, "\"\"\"\n  \n  a\n  \n  \"\"\"", "\na\n")
	check_text(t, "\"\"\" \na\n\"\"\"", "a")
	check_text(t, "\"\"\"\n\"\"\"", "\"\"\"")
	check_text(t, "\"\"\"\n  \"\"\"\n", "\"\"\"\n")
	check_text(t, "```\n  ```", "```")
	check_text(t, "\"\"\"\n\"\"\" // following text", "\"\"\" // following text")
	check_text(t, "\"\"\"\n\n\"\"\"", "")
}

@(test)
one_newline_text_can_exceed_the_literal_token :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "\"\"\"\n\"\"\" // following text", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens: [8]lexer.Token
	messages: [8]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, tokens[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) || !testing.expect(t, !lexical.has_errors) {return}
	buffer := [?]u8{11, 22}
	result, error := decode_text(snapshot, tokens[0], buffer[:])
	testing.expect_value(t, error, Error.Insufficient_Buffer)
	testing.expect_value(t, result.byte_count, len("\"\"\" // following text"))
	testing.expect_value(t, buffer, ([2]u8{11, 22}))
}

@(test)
value_errors_are_structured_and_do_not_modify_buffers :: proc(t: ^testing.T) {
	Example :: struct { text, code, message: string }
	examples := [?]Example{
		{"\"\\U00110000\"", "LIT003", "Syntax Error: Invalid string literal"},
		{"\"\\400\"", "LIT003", "Syntax Error: Invalid string literal"},
		{"'\\777'", "LIT003", "Syntax Error: Invalid rune literal"},
		{"\"\"\"\\U00110000\"\"\"", "LIT003", "Syntax Error: Invalid escape sequence in string literal"},
		{"\"\"\"a\nb\n\"\"\"", "LIT004", ""},
		{"\"\"\"\na\"\"\"", "LIT005", ""},
		{"\"\"\"\n a\n  \"\"\"", "LIT006", ""},
		{"\"\"\"\n\ta\n    \"\"\"", "LIT006", ""},
	}
	for example in examples {
		snapshot, creation_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {
			return
		}
		tokens: [8]lexer.Token
		messages: [8]diagnostic.Message
		lexical, _ := lexer.scan(snapshot, tokens[:], messages[:])
		testing.expect(t, !lexical.has_errors)
		buffer := [?]u8{11, 22, 33, 44}
		result, error := decode_text(snapshot, tokens[0], buffer[:])
		testing.expect_value(t, error, Error.None)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, result.diagnostic.code, example.code)
		if example.message != "" {
			testing.expect_value(t, result.diagnostic.message, example.message)
			testing.expect_value(t, result.diagnostic.primary, source.Span{1, 0, 0})
		}
		testing.expect(t, diagnostic.validate(result.diagnostic))
		testing.expect_value(t, buffer, ([4]u8{11, 22, 33, 44}))
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
multiline_indentation_findings_identify_reason_and_content_position :: proc(t: ^testing.T) {
	Example :: struct {text, message: string, offset: u64}
	examples := [?]Example{
		{"package p\nx :: \"\"\"\n  x\n y\n  \"\"\"\n", "Syntax Error: This line is indented less than the closing delimiter of the multi-line string literal", 24},
		{"package p\nx :: \"\"\"\n  \"\"\"\ny :: 1\n", "Syntax Error: This line is indented less than the closing delimiter of the multi-line string literal", 24},
		{"package p\nx :: \"\"\"\n\tx\n    \"\"\"\n", "Syntax Error: The indentation of this line does not match the closing delimiter of the multi-line string literal", 20},
		{"package p\nx :: \"\"\"\n \t x\n    \"\"\"\n", "Syntax Error: The indentation of this line does not match the closing delimiter of the multi-line string literal", 22},
	}
	for example in examples {
		snapshot, creation_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {return}
		tokens: [32]lexer.Token
		messages: [8]diagnostic.Message
		lexical, lexical_error := lexer.scan(snapshot, tokens[:], messages[:])
		if !testing.expect_value(t, lexical_error, lexer.Error.None) || !testing.expect(t, !lexical.has_errors) {
			source.destroy_snapshot(&snapshot)
			return
		}
		for token in tokens[:lexical.token_count] {
			if token.kind != .Multiline_String {continue}
			measured, measure_error := measure_text(snapshot, token)
			output := [?]u8{11, 22, 33}
			decoded, decode_error := decode_text(snapshot, token, output[:])
			testing.expect_value(t, measure_error, Error.None)
			testing.expect_value(t, decode_error, Error.None)
			testing.expect(t, measured.has_errors && decoded.has_errors)
			testing.expect_value(t, decoded.diagnostic.code, "LIT006")
			testing.expect_value(t, decoded.diagnostic.message, example.message)
			testing.expect_value(t, decoded.diagnostic.primary, source.Span{1, example.offset, example.offset})
			testing.expect_value(t, measured.diagnostic.primary, decoded.diagnostic.primary)
			testing.expect_value(t, output, ([3]u8{11, 22, 33}))
		}
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
short_buffers_and_invalid_tokens_are_api_failures :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "\"λ🙂\"", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	token := lexer.Token{kind = .String, span = source.Span{1, 0, 8}}
	buffer := [?]u8{11, 22}
	result, error := decode_text(snapshot, token, buffer[:])
	testing.expect_value(t, error, Error.Insufficient_Buffer)
	testing.expect_value(t, result.byte_count, 6)
	token.malformed = true
	_, malformed := decode_text(snapshot, token, buffer[:])
	testing.expect_value(t, malformed, Error.Insufficient_Buffer)
	_, no_source := decode_text(nil, token, buffer[:])
	testing.expect_value(t, no_source, Error.Invalid_Source)
	testing.expect_value(t, buffer, ([2]u8{11, 22}))
}
