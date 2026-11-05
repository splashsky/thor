package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_proc_where_nonboolean.
@(test)
retained_generic_call_reports_nonboolean_where :: proc(t: ^testing.T) {
	text := "f::proc(x:$T) where 1{}\nf(1)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Dollar, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 12}}, {kind = .Close_Paren, span = {1, 12, 13}},
		{kind = .Kw_Where, span = {1, 14, 19}}, {kind = .Integer, span = {1, 20, 21}},
		{kind = .Open_Brace, span = {1, 21, 22}}, {kind = .Close_Brace, span = {1, 22, 23}},
		{kind = .Identifier, span = {1, 24, 25}}, {kind = .Open_Paren, span = {1, 25, 26}},
		{kind = .Integer, span = {1, 26, 27}}, {kind = .Close_Paren, span = {1, 27, 28}},
		{kind = .EOF, span = {1, 28, 28}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 28}, {0, 19}}, {.Value_Declaration, 1, {1, 0, 23}, {0, 14}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 23}, {3, 14}},
		{.Expression_List, 4, {1, 3, 23}, {3, 14}}, {.Procedure_Expression, 5, {1, 3, 23}, {3, 14}},
		{.Procedure_Type, 6, {1, 3, 21}, {3, 12}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 13}, {4, 10}}, {.Parameter_Declaration, 9, {1, 8, 12}, {5, 9}},
		{.Name_List, 10, {1, 8, 9}, {5, 6}}, {.Name, 11, {1, 8, 9}, {5, 6}},
		{.Operator, 10, {1, 9, 10}, {6, 7}}, {.Polymorphic_Type, 10, {1, 10, 12}, {7, 9}},
		{.Operator, 14, {1, 10, 11}, {7, 8}}, {.Name, 14, {1, 11, 12}, {8, 9}},
		{.Where_Clause, 7, {1, 14, 21}, {10, 12}}, {.Operator, 17, {1, 14, 19}, {10, 11}},
		{.Expression_List, 17, {1, 20, 21}, {11, 12}}, {.Literal_Expression, 19, {1, 20, 21}, {11, 12}},
		{.Region, 6, {1, 21, 23}, {12, 14}}, {.Block_Statement, 21, {1, 21, 23}, {12, 14}},
		{.Call_Expression, 1, {1, 24, 28}, {14, 18}}, {.Identifier_Expression, 23, {1, 24, 25}, {14, 15}},
		{.Argument_List, 23, {1, 25, 28}, {15, 18}}, {.Literal_Expression, 25, {1, 26, 27}, {16, 17}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
	owner, _ := artifact_symbol(fixture.artifact, "f", fixture.scope, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
	reader := Number_Literal_Reader{user_data = &text, decode = retained_conditional_test_number}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree, number_reader = reader}}
	runtime, _ := artifact_scope(fixture.artifact, 0, .Package)
	members, _ := artifact_scope(fixture.artifact, 0, .Block)
	context_type, _ := retained_struct_type(fixture.artifact, members)
	_, _ = artifact_symbol(fixture.artifact, "Context", runtime, .Type_Name, context_type, false, {})
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := retained_generic_syntax_test_input(fixture)
	input.scope, input.node, input.diagnostics, input.declaration_files = file, 23, &sink, files[:]
	input.number_reader, input.runtime_scope, input.context_availability = reader, runtime, .Available
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 20, 21})
		testing.expect_value(t, messages[1].primary, source.Span{1, 24, 28})
		testing.expect_value(t, messages[1].message, "at caller location")
	}
}
