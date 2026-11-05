package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_return_nested_pointer and its wrapped form.
@(test)
retained_generic_return_finds_pointer_element_name :: proc(t: ^testing.T) {
	text := "^$U"
	tokens := [?]syntax.Token{
		{kind = .Pointer, span = {1, 0, 1}}, {kind = .Dollar, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .EOF, span = {1, 3, 3}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 3}, {0, 4}}, {.Pointer_Type, 1, {1, 0, 3}, {0, 3}},
		{.Operator, 2, {1, 0, 1}, {0, 1}}, {.Polymorphic_Type, 2, {1, 1, 3}, {1, 3}},
		{.Operator, 4, {1, 1, 2}, {1, 2}}, {.Name, 4, {1, 2, 3}, {2, 3}},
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
		input.diagnostics = &sink
		header: Retained_Generic_Header
		reported, error := retained_generic_return_error(input, 2, &header)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, reported)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, source.Span{1, 2 + u64(index), 3 + u64(index)})
			testing.expect_value(t, messages[0].message, "Undeclared polymorphic parameter 'U' in return type")
		}
	}
}
