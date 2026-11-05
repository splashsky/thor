package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_record_type_value_argument_budget and its wrapped form.
@(test)
retained_generic_record_value_argument_keeps_parentheses :: proc(t: ^testing.T) {
	text := "1"
	tokens := [?]syntax.Token{
		{kind = .Integer, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 1}, {0, 2}}, {.Literal_Expression, 1, {1, 0, 1}, {0, 1}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
		messages: [1]diagnostic.Message
		storage: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := retained_generic_syntax_test_input(fixture)
		input.node, input.diagnostics = 2, &sink
		report: Uncovered_Report
		testing.expect_value(t, retained_generic_record_value_argument_error(input, 2, "T", &report), Error.None)
		if testing.expect_value(t, sink.message_count, 1) {
			expected := "Expected a type for the argument 'T', got (1)" if index == 1 else "Expected a type for the argument 'T', got 1"
			end := u64(3) if index == 1 else u64(1)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
			testing.expect_value(t, messages[0].message, expected)
		}
	}
}
