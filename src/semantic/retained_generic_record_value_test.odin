package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_record_type_value_argument_budget.
@(test)
retained_generic_record_type_parameter_rejects_value :: proc(t: ^testing.T) {
	text := "Box::struct(T:typeid){}\nBox(1)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}}, {kind = .Colon, span = {1, 3, 4}},
		{kind = .Colon, span = {1, 4, 5}}, {kind = .Kw_Struct, span = {1, 5, 11}},
		{kind = .Open_Paren, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
		{kind = .Colon, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 20}},
		{kind = .Close_Paren, span = {1, 20, 21}}, {kind = .Open_Brace, span = {1, 21, 22}},
		{kind = .Close_Brace, span = {1, 22, 23}}, {kind = .Identifier, span = {1, 24, 27}},
		{kind = .Open_Paren, span = {1, 27, 28}}, {kind = .Integer, span = {1, 28, 29}},
		{kind = .Close_Paren, span = {1, 29, 30}}, {kind = .EOF, span = {1, 30, 30}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 30}, {0, 16}}, {.Value_Declaration, 1, {1, 0, 23}, {0, 11}},
		{.Name, 2, {1, 0, 3}, {0, 1}}, {.Value_Region, 2, {1, 5, 23}, {3, 11}},
		{.Expression_List, 4, {1, 5, 23}, {3, 11}}, {.Struct_Type, 5, {1, 5, 23}, {3, 11}},
		{.Operator, 6, {1, 5, 11}, {3, 4}}, {.Parameter_List, 6, {1, 11, 21}, {4, 9}},
		{.Parameter_Declaration, 8, {1, 12, 20}, {5, 8}}, {.Name_List, 9, {1, 12, 13}, {5, 6}},
		{.Name, 10, {1, 12, 13}, {5, 6}}, {.Operator, 9, {1, 13, 14}, {6, 7}},
		{.Identifier_Expression, 9, {1, 14, 20}, {7, 8}}, {.Field_List, 6, {1, 21, 23}, {9, 11}},
		{.Call_Expression, 1, {1, 24, 30}, {11, 15}}, {.Identifier_Expression, 15, {1, 24, 27}, {11, 12}},
		{.Argument_List, 15, {1, 27, 30}, {12, 15}}, {.Literal_Expression, 17, {1, 28, 29}, {13, 14}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
	owner, _ := artifact_symbol(fixture.artifact, "Box", fixture.scope, .Constant, 0, false, {1, 0, 3})
	testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree}}
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 1}
	input := retained_generic_syntax_test_input(fixture)
	input.scope, input.node, input.diagnostics, input.declaration_files = file, 15, &sink, files[:]
	input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, sink.error_count, 1)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 28, 29})
		testing.expect_value(t, messages[0].message, "Expected a type for the argument 'T', got 1")
	}
}
