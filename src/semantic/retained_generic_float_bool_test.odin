package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_value_float_bool and its wrapped form.
@(test)
retained_generic_float_value_rejects_boolean_parameter :: proc(t: ^testing.T) {
	for wrapped in ([?]bool{false, true}) {
		text := "0.5"
		digit := u8(5)
		if wrapped {text, digit = "(0.0)", 0}
		tokens := [4]syntax.Token{
			{kind = .Float, span = {1, 0, 3}}, {kind = .EOF, span = {1, 3, 3}}, {}, {},
		}
		nodes := [3]syntax.Node{
			{.File, 0, {1, 0, 3}, {0, 2}}, {.Literal_Expression, 1, {1, 0, 3}, {0, 1}}, {},
		}
		token_count, node_count := 2, 2
		if wrapped {
			tokens = {
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Float, span = {1, 1, 4}},
				{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
			}
			nodes = {
				{.File, 0, {1, 0, 5}, {0, 4}}, {.Parenthesized_Expression, 1, {1, 0, 5}, {0, 3}},
				{.Literal_Expression, 2, {1, 1, 4}, {1, 2}},
			}
			token_count, node_count = 4, 3
		}
		fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:token_count], nodes[:node_count])
		if !ok {return}
		defer retained_generic_syntax_test_close(&fixture)
		boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
		digits := [1]u8{digit}
		number := literal.Number{kind = .Decimal, base = 10, digits = digits[:], fraction_digits = 1}
		messages: [1]diagnostic.Message
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := retained_generic_syntax_test_input(fixture)
		input.number_reader = {user_data = &number, decode = retained_literal_test_operand_number}
		input.diagnostics = &sink
		report: Uncovered_Report
		handled, error := retained_generic_value_bool_mismatch(input, 2, boolean, 0, {}, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, handled)
		if testing.expect_value(t, sink.message_count, 1) {
			expected := "Cannot convert '0.5' to 'bool' from 'untyped float', got 1.0/2"
			end := u64(3)
			if wrapped {
				expected = "Cannot convert '(0.0)' to 'bool' from 'untyped float', got 0 - Did you want 'false'?"
				end = 5
			}
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
			testing.expect_value(t, messages[0].message, expected)
		}
	}
}
