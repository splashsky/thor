package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
retained_generic_string_value_decode :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	text := (^string)(user_data)^
	if token.kind != .String || len(text) > len(output) {return {}, false, .Invalid_Value}
	copy(output, text)
	return {byte_count = len(text)}, true, .None
}

// Reference: m3generics_value_string_integer and its wrapped form.
@(test)
retained_generic_string_value_rejects_integer_parameter :: proc(t: ^testing.T) {
	text := "\"hi\""
	tokens := [?]syntax.Token{
		{kind = .String, span = {1, 0, 4}}, {kind = .EOF, span = {1, 4, 4}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 4}, {0, 2}}, {.Literal_Expression, 1, {1, 0, 4}, {0, 1}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	contents := "hi"
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
		integer, _ := retained_typed_basic(fixture.artifact, .Int)
		boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
		messages: [1]diagnostic.Message
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := retained_generic_syntax_test_input(fixture)
		input.text_reader = {user_data = &contents, decode = retained_generic_string_value_decode}
		input.diagnostics = &sink
		for destination, destination_index in ([?]Type_ID{integer, boolean}) {
			sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			report: Uncovered_Report
			handled, error := retained_generic_value_mismatch(input, 2, destination, 0, {}, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect(t, handled)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "Cannot convert '\"hi\"' to 'int' from 'untyped string', got \"hi\""
				if index == 1 {expected = "Cannot convert '(\"hi\")' to 'int' from 'untyped string', got \"hi\""}
				if destination_index == 1 {
					expected = "Cannot convert '\"hi\"' to 'bool' from 'untyped string', got \"hi\""
					if index == 1 {expected = "Cannot convert '(\"hi\")' to 'bool' from 'untyped string', got \"hi\""}
				}
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4 + u64(index * 2)})
				testing.expect_value(t, messages[0].message, expected)
			}
		}
	}
}
