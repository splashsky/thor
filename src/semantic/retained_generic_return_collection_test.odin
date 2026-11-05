package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_return_nested_slice and m3generics_return_nested_multi_pointer.
@(test)
retained_generic_return_finds_slice_and_multipointer_names :: proc(t: ^testing.T) {
	slice_tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}}, {kind = .Close_Bracket, span = {1, 1, 2}},
		{kind = .Dollar, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
		{kind = .EOF, span = {1, 4, 4}},
	}
	slice_nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 4}, {0, 5}}, {.Slice_Type, 1, {1, 0, 4}, {0, 4}},
		{.Type_Parameters, 2, {1, 0, 2}, {0, 2}}, {.Polymorphic_Type, 2, {1, 2, 4}, {2, 4}},
		{.Operator, 4, {1, 2, 3}, {2, 3}}, {.Name, 4, {1, 3, 4}, {3, 4}},
	}
	multi_tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}}, {kind = .Pointer, span = {1, 1, 2}},
		{kind = .Close_Bracket, span = {1, 2, 3}}, {kind = .Dollar, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
	}
	multi_nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 5}, {0, 6}}, {.Multi_Pointer_Type, 1, {1, 0, 5}, {0, 5}},
		{.Type_Parameters, 2, {1, 0, 3}, {0, 3}}, {.Operator, 3, {1, 1, 2}, {1, 2}},
		{.Polymorphic_Type, 2, {1, 3, 5}, {3, 5}}, {.Operator, 5, {1, 3, 4}, {3, 4}},
		{.Name, 5, {1, 4, 5}, {4, 5}},
	}
	slice, slice_ok := retained_generic_syntax_test_open(t, "[]$U", slice_tokens[:], slice_nodes[:])
	if !slice_ok {return}
	defer retained_generic_syntax_test_close(&slice)
	wrapped_slice, wrapped_slice_ok := retained_generic_syntax_test_wrap(t, "[]$U", slice_tokens[:], slice_nodes[:])
	if !wrapped_slice_ok {return}
	defer retained_generic_syntax_test_close(&wrapped_slice)
	multi, multi_ok := retained_generic_syntax_test_open(t, "[^]$U", multi_tokens[:], multi_nodes[:])
	if !multi_ok {return}
	defer retained_generic_syntax_test_close(&multi)
	wrapped_multi, wrapped_multi_ok := retained_generic_syntax_test_wrap(t, "[^]$U", multi_tokens[:], multi_nodes[:])
	if !wrapped_multi_ok {return}
	defer retained_generic_syntax_test_close(&wrapped_multi)
	starts := [4]u64{3, 4, 4, 5}
	for fixture, index in ([?]Retained_Generic_Syntax_Test{slice, wrapped_slice, multi, wrapped_multi}) {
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
			testing.expect_value(t, messages[0].primary, source.Span{1, starts[index], starts[index] + 1})
			testing.expect_value(t, messages[0].message, "Undeclared polymorphic parameter 'U' in return type")
		}
	}
}
