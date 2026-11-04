package semantic

import "../diagnostic"
import "../syntax"
import "core:testing"

// Reference: m3generics_return_undeclared.
@(test)
retained_generic_undeclared_return_names_are_diagnosed :: proc(t: ^testing.T) {
	text := "$U"
	tokens := [?]syntax.Token{
		{kind = .Dollar, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
		{kind = .EOF, span = {1, 2, 2}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 2}, {0, 3}}, {.Polymorphic_Type, 1, {1, 0, 2}, {0, 2}},
		{.Operator, 2, {1, 0, 1}, {0, 1}}, {.Name, 2, {1, 1, 2}, {1, 2}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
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
		testing.expect_value(t, messages[0].primary.start, u64(1))
		testing.expect_value(t, messages[0].primary.end, u64(2))
		testing.expect_value(t, messages[0].message, "Undeclared polymorphic parameter 'U' in return type")
	}
	input.diagnostics = nil
	reported, error = retained_generic_return_error(input, 2, &header)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !reported)
}
