package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_inferred_array and m3fmt_inferred_array_outside.
@(test)
retained_inferred_array_literal :: proc(t: ^testing.T) {
	text := "[?]i32{3,5}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}}, {kind = .Question, span = {1, 1, 2}},
		{kind = .Close_Bracket, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 6}},
		{kind = .Open_Brace, span = {1, 6, 7}}, {kind = .Integer, span = {1, 7, 8}},
		{kind = .Comma, span = {1, 8, 9}}, {kind = .Integer, span = {1, 9, 10}},
		{kind = .Close_Brace, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 10}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 9}},
		{kind = .Array_Type, parent = 2, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Type_Parameters, parent = 3, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Operator, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 3, 6}, tokens = {3, 4}},
		{kind = .Element_List, parent = 2, span = {1, 6, 11}, tokens = {4, 9}},
		{kind = .Literal_Expression, parent = 7, span = {1, 7, 8}, tokens = {5, 6}},
		{kind = .Literal_Expression, parent = 7, span = {1, 9, 10}, tokens = {7, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := retained_typed_basic(artifact, .I32)
	_, _ = artifact_symbol(artifact, "i32", scope, .Type_Name, integer, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	info, info_error := type_info(artifact, value.type)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Array)
	testing.expect_value(t, info.elem_a, integer)
	testing.expect_value(t, info.count, u64(2))
	stored := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1]
	testing.expect_value(t, len(stored.compound_elements), 2)

	input.node = 3
	_, error = retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
