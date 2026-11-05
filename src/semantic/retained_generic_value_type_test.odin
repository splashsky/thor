package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_value_type_argument and m3generics_value_nonconstant_scalar.
@(test)
retained_generic_value_parameter_rejects_type :: proc(t: ^testing.T) {
	for float_target in ([?]bool{false, true}) {retained_generic_value_type_call_test(t, float_target)}
}

@(private="package")
retained_generic_value_type_call_test :: proc(t: ^testing.T, float_target: bool) {
	text := "f::proc($N:f32){}\nf(int)" if float_target else "f::proc($N:int){}\nf(int)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Dollar, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 14}}, {kind = .Close_Paren, span = {1, 14, 15}},
		{kind = .Open_Brace, span = {1, 15, 16}}, {kind = .Close_Brace, span = {1, 16, 17}},
		{kind = .Identifier, span = {1, 18, 19}}, {kind = .Open_Paren, span = {1, 19, 20}},
		{kind = .Identifier, span = {1, 20, 23}}, {kind = .Close_Paren, span = {1, 23, 24}},
		{kind = .EOF, span = {1, 24, 24}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 24}, {0, 17}}, {.Value_Declaration, 1, {1, 0, 17}, {0, 12}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 17}, {3, 12}},
		{.Expression_List, 4, {1, 3, 17}, {3, 12}}, {.Procedure_Expression, 5, {1, 3, 17}, {3, 12}},
		{.Procedure_Type, 6, {1, 3, 15}, {3, 10}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 15}, {4, 10}}, {.Parameter_Declaration, 9, {1, 8, 14}, {5, 9}},
		{.Name_List, 10, {1, 8, 10}, {5, 7}}, {.Polymorphic_Name, 11, {1, 8, 10}, {5, 7}},
		{.Operator, 12, {1, 8, 9}, {5, 6}}, {.Name, 12, {1, 9, 10}, {6, 7}},
		{.Operator, 10, {1, 10, 11}, {7, 8}}, {.Identifier_Expression, 10, {1, 11, 14}, {8, 9}},
		{.Region, 6, {1, 15, 17}, {10, 12}}, {.Block_Statement, 17, {1, 15, 17}, {10, 12}},
		{.Call_Expression, 1, {1, 18, 24}, {12, 16}}, {.Identifier_Expression, 19, {1, 18, 19}, {12, 13}},
		{.Argument_List, 19, {1, 19, 24}, {13, 16}}, {.Identifier_Expression, 21, {1, 20, 23}, {14, 15}},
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
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 20, 23})
		testing.expect_value(t, messages[0].message, "Expected a constant value for this polymorphic name parameter, got int")
	}
}
