package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
Retained_Generic_Scalar_Test_Kind :: enum {Boolean, String, Integer, Float}

// Reference: m3generics_value_cross_scalar and its wrapped form.
@(test)
retained_generic_scalar_value_mismatches :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		kind: Retained_Generic_Scalar_Test_Kind,
		float_target: bool,
		plain, wrapped: string,
	}{
		{"true", .Boolean, true, "Cannot convert 'true' to 'f32' from 'untyped bool', got true", "Cannot convert '(true)' to 'f32' from 'untyped bool', got true"},
		{"\"hi\"", .String, true, "Cannot convert '\"hi\"' to 'f32' from 'untyped string', got \"hi\"", "Cannot convert '(\"hi\")' to 'f32' from 'untyped string', got \"hi\""},
		{"false", .Boolean, false, "Cannot convert 'false' to 'string' from 'untyped bool', got false", "Cannot convert '(false)' to 'string' from 'untyped bool', got false"},
		{"0", .Integer, false, "Cannot convert '0' to 'string' from 'untyped integer', got 0 - Did you want '\"\"'?", "Cannot convert '(0)' to 'string' from 'untyped integer', got 0 - Did you want '\"\"'?"},
		{"0.0", .Float, false, "Cannot convert '0.0' to 'string' from 'untyped float', got 0 - Did you want '\"\"'?", "Cannot convert '(0.0)' to 'string' from 'untyped float', got 0 - Did you want '\"\"'?"},
		{"1", .Integer, false, "Cannot convert '1' to 'string' from 'untyped integer', got 1", "Cannot convert '(1)' to 'string' from 'untyped integer', got 1"},
	}) {
		end := u64(len(example.text))
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, end}}, {kind = .EOF, span = {1, end, end}},
		}
		if example.kind == .String {tokens[0].kind = .String}
		if example.kind == .Integer {tokens[0].kind = .Integer}
		if example.kind == .Float {tokens[0].kind = .Float}
		kind := syntax.Kind.Identifier_Expression if example.kind == .Boolean else syntax.Kind.Literal_Expression
		nodes := [?]syntax.Node{
			{.File, 0, {1, 0, end}, {0, 2}}, {kind, 1, {1, 0, end}, {0, 1}},
		}
		plain, ok := retained_generic_syntax_test_open(t, example.text, tokens[:], nodes[:])
		if !ok {return}
		defer retained_generic_syntax_test_close(&plain)
		wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, example.text, tokens[:], nodes[:])
		if !wrapped_ok {return}
		defer retained_generic_syntax_test_close(&wrapped)
		for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
			destination, _ := retained_typed_basic(fixture.artifact, .F32 if example.float_target else .String)
			messages: [1]diagnostic.Message
			storage: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input := retained_generic_syntax_test_input(fixture)
			contents := "hi"
			digits := [1]u8{0}
			if example.text == "1" {digits[0] = 1}
			number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
			if example.kind == .Float {number.kind, number.fraction_digits = .Decimal, 1}
			input.text_reader = {user_data = &contents, decode = retained_generic_string_value_decode}
			input.number_reader = {user_data = &number, decode = retained_literal_test_operand_number}
			input.diagnostics = &sink
			report: Uncovered_Report
			handled, error := retained_generic_value_mismatch(input, 2, destination, 0, {}, &report)
			testing.expect_value(t, error, Error.None)
			testing.expectf(t, handled, "unhandled %s", example.text)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := example.plain if index == 0 else example.wrapped
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, end + u64(index * 2)})
				testing.expect_value(t, messages[0].message, expected)
			}
		}
	}
}
