package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_value_integer_bool and its wrapped form.
@(test)
retained_generic_integer_value_rejects_boolean_parameter :: proc(t: ^testing.T) {
	text := "f::proc($B:bool){}\nf(1)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Dollar, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 15}}, {kind = .Close_Paren, span = {1, 15, 16}},
		{kind = .Open_Brace, span = {1, 16, 17}}, {kind = .Close_Brace, span = {1, 17, 18}},
		{kind = .Identifier, span = {1, 19, 20}}, {kind = .Open_Paren, span = {1, 20, 21}},
		{kind = .Integer, span = {1, 21, 22}}, {kind = .Close_Paren, span = {1, 22, 23}},
		{kind = .EOF, span = {1, 23, 23}},
	}

	@(test)
	retained_generic_zero_value_suggests_false :: proc(t: ^testing.T) {
		text := "0"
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
			view, view_error := source.view(fixture.snapshot)
			if !testing.expect_value(t, view_error, source.Error.None) {return}
			selected_text := view.text
			boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
			messages: [1]diagnostic.Message
			storage: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input := retained_generic_syntax_test_input(fixture)
			input.number_reader = {user_data = &selected_text, decode = retained_conditional_test_number}
			report: Uncovered_Report
			handled, error := retained_generic_value_bool_mismatch(input, 2, boolean, 0, {}, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect(t, !handled)
			input.diagnostics = &sink
			handled, error = retained_generic_value_bool_mismatch(input, 2, boolean, 0, {}, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect(t, handled)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"
				if index == 1 {expected = "Cannot convert '(0)' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"}
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 1 + u64(index * 2)})
				testing.expect_value(t, messages[0].message, expected)
			}
		}
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 23}, {0, 17}}, {.Value_Declaration, 1, {1, 0, 18}, {0, 12}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 18}, {3, 12}},
		{.Expression_List, 4, {1, 3, 18}, {3, 12}}, {.Procedure_Expression, 5, {1, 3, 18}, {3, 12}},
		{.Procedure_Type, 6, {1, 3, 16}, {3, 10}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 16}, {4, 10}}, {.Parameter_Declaration, 9, {1, 8, 15}, {5, 9}},
		{.Name_List, 10, {1, 8, 10}, {5, 7}}, {.Polymorphic_Name, 11, {1, 8, 10}, {5, 7}},
		{.Operator, 12, {1, 8, 9}, {5, 6}}, {.Name, 12, {1, 9, 10}, {6, 7}},
		{.Operator, 10, {1, 10, 11}, {7, 8}}, {.Identifier_Expression, 10, {1, 11, 15}, {8, 9}},
		{.Region, 6, {1, 16, 18}, {10, 12}}, {.Block_Statement, 17, {1, 16, 18}, {10, 12}},
		{.Call_Expression, 1, {1, 19, 23}, {12, 16}}, {.Identifier_Expression, 19, {1, 19, 20}, {12, 13}},
		{.Argument_List, 19, {1, 20, 23}, {13, 16}}, {.Literal_Expression, 21, {1, 21, 22}, {14, 15}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
	owner, _ := artifact_symbol(fixture.artifact, "f", fixture.scope, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree}}
	messages: [1]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := retained_generic_syntax_test_input(fixture)
	input.scope, input.node, input.diagnostics, input.declaration_files = file, 19, &sink, files[:]
	input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 21, 22})
		testing.expect_value(t, messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
	}
}
