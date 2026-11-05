package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_return_redeclared_name and its wrapped form.
@(test)
retained_generic_return_reports_previous_name_location :: proc(t: ^testing.T) {
	text := "T $T"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dollar, span = {1, 2, 3}},
		{kind = .Identifier, span = {1, 3, 4}}, {kind = .EOF, span = {1, 4, 4}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 4}, {0, 4}}, {.Polymorphic_Type, 1, {1, 2, 4}, {1, 3}},
		{.Operator, 2, {1, 2, 3}, {1, 2}}, {.Name, 2, {1, 3, 4}, {2, 3}},
	}
	wrapped_text := "T ($T)"
	wrapped_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 2, 3}},
		{kind = .Dollar, span = {1, 3, 4}}, {kind = .Identifier, span = {1, 4, 5}},
		{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .EOF, span = {1, 6, 6}},
	}
	wrapped_nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 6}, {0, 6}}, {.Parenthesized_Expression, 1, {1, 2, 6}, {1, 5}},
		{.Polymorphic_Type, 2, {1, 3, 5}, {2, 4}}, {.Operator, 3, {1, 3, 4}, {2, 3}},
		{.Name, 3, {1, 4, 5}, {3, 4}},
	}
	for wrapped in ([?]bool{false, true}) {
		selected_text, selected_tokens, selected_nodes := text, tokens[:], nodes[:]
		span := source.Span{1, 3, 4}
		if wrapped {
			selected_text, selected_tokens, selected_nodes = wrapped_text, wrapped_tokens[:], wrapped_nodes[:]
			span = {1, 4, 5}
		}
		fixture, ok := retained_generic_syntax_test_open(t, selected_text, selected_tokens, selected_nodes)
		if !ok {return}
		defer retained_generic_syntax_test_close(&fixture)
		header: Retained_Generic_Header
		header.names = make([dynamic]Retained_Generic_Header_Name, 0, 1, context.allocator)
		defer delete(header.names)
		append(&header.names, {name = "T", span = {1, 0, 1}, type_parameter = true})
		messages: [1]diagnostic.Message
		notes: [1]string
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := retained_generic_syntax_test_input(fixture)
		input.diagnostics = &sink
		reported, error := retained_generic_return_error(input, 2, &header)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, reported)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, span)
			testing.expect_value(t, messages[0].message, "Undeclared polymorphic parameter 'T' in return type")
			if testing.expect_value(t, len(messages[0].notes), 1) {
				testing.expect_value(t, messages[0].notes[0], "\tat input.odin(1:1)")
			}
		}
	}
}
