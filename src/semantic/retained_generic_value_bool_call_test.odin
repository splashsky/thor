package semantic

import "../syntax"
import "core:testing"

// Reference: m3generics_value_bool_binding.
@(test)
retained_generic_boolean_values_select_distinct_instances :: proc(t: ^testing.T) {
	text := "f::proc($B:bool)->bool{return B}\nf(true)\nf(false)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Dollar, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 15}}, {kind = .Close_Paren, span = {1, 15, 16}},
		{kind = .Arrow, span = {1, 16, 18}}, {kind = .Identifier, span = {1, 18, 22}},
		{kind = .Open_Brace, span = {1, 22, 23}}, {kind = .Kw_Return, span = {1, 23, 29}},
		{kind = .Identifier, span = {1, 30, 31}}, {kind = .Close_Brace, span = {1, 31, 32}},
		{kind = .Identifier, span = {1, 33, 34}}, {kind = .Open_Paren, span = {1, 34, 35}},
		{kind = .Identifier, span = {1, 35, 39}}, {kind = .Close_Paren, span = {1, 39, 40}},
		{kind = .Identifier, span = {1, 41, 42}}, {kind = .Open_Paren, span = {1, 42, 43}},
		{kind = .Identifier, span = {1, 43, 48}}, {kind = .Close_Paren, span = {1, 48, 49}},
		{kind = .EOF, span = {1, 49, 49}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 49}, {0, 25}}, {.Value_Declaration, 1, {1, 0, 32}, {0, 16}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 32}, {3, 16}},
		{.Expression_List, 4, {1, 3, 32}, {3, 16}}, {.Procedure_Expression, 5, {1, 3, 32}, {3, 16}},
		{.Procedure_Type, 6, {1, 3, 22}, {3, 12}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 16}, {4, 10}}, {.Parameter_Declaration, 9, {1, 8, 15}, {5, 9}},
		{.Name_List, 10, {1, 8, 10}, {5, 7}}, {.Polymorphic_Name, 11, {1, 8, 10}, {5, 7}},
		{.Operator, 12, {1, 8, 9}, {5, 6}}, {.Name, 12, {1, 9, 10}, {6, 7}},
		{.Operator, 10, {1, 10, 11}, {7, 8}}, {.Identifier_Expression, 10, {1, 11, 15}, {8, 9}},
		{.Operator, 7, {1, 16, 18}, {10, 11}}, {.Result_List, 7, {1, 18, 22}, {11, 12}},
		{.Identifier_Expression, 18, {1, 18, 22}, {11, 12}}, {.Region, 6, {1, 22, 32}, {12, 16}},
		{.Block_Statement, 20, {1, 22, 32}, {12, 16}}, {.Return_Statement, 21, {1, 23, 31}, {13, 15}},
		{.Operator, 22, {1, 23, 29}, {13, 14}}, {.Expression_List, 22, {1, 30, 31}, {14, 15}},
		{.Identifier_Expression, 24, {1, 30, 31}, {14, 15}},
		{.Call_Expression, 1, {1, 33, 40}, {16, 20}}, {.Identifier_Expression, 26, {1, 33, 34}, {16, 17}},
		{.Argument_List, 26, {1, 34, 40}, {17, 20}}, {.Identifier_Expression, 28, {1, 35, 39}, {18, 19}},
		{.Call_Expression, 1, {1, 41, 49}, {20, 24}}, {.Identifier_Expression, 30, {1, 41, 42}, {20, 21}},
		{.Argument_List, 30, {1, 42, 49}, {21, 24}}, {.Identifier_Expression, 32, {1, 43, 48}, {22, 23}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
	owner, _ := artifact_symbol(fixture.artifact, "f", fixture.scope, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree}}
	runtime, _ := artifact_scope(fixture.artifact, 0, .Package)
	members, _ := artifact_scope(fixture.artifact, 0, .Block)
	context_type, _ := retained_struct_type(fixture.artifact, members)
	_, _ = artifact_symbol(fixture.artifact, "Context", runtime, .Type_Name, context_type, false, {})
	input := retained_generic_syntax_test_input(fixture)
	input.scope, input.declaration_files = file, files[:]
	input.runtime_scope, input.context_availability = runtime, .Available
	boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
	for id in ([?]syntax.Node_ID{26, 30, 26}) {
		input.node = id
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Value)
		equal, equal_error := types_equal(fixture.artifact, value.type, boolean)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
	testing.expect_value(t, len((^Artifact_Data)(fixture.artifact).generic_instances), 2)
}
