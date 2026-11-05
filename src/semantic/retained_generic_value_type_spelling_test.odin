package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_value_type_argument and its wrapped form.
@(test)
retained_generic_type_value_argument_keeps_parentheses :: proc(t: ^testing.T) {
	text := "int"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}}, {kind = .EOF, span = {1, 3, 3}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 3}, {0, 2}}, {.Identifier_Expression, 1, {1, 0, 3}, {0, 1}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
		integer, _ := retained_typed_basic(fixture.artifact, .Int)
		messages: [1]diagnostic.Message
		storage: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := retained_generic_syntax_test_input(fixture)
		input.diagnostics = &sink
		report: Uncovered_Report
		handled, error := retained_generic_nonconstant_value(input, 2, integer, 0, {}, &report, true)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, handled)
		if testing.expect_value(t, sink.message_count, 1) {
			expected := "Expected a constant value for this polymorphic name parameter, got (int)" if index == 1 else "Expected a constant value for this polymorphic name parameter, got int"
			end := u64(5) if index == 1 else u64(3)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
			testing.expect_value(t, messages[0].message, expected)
		}
	}
}
