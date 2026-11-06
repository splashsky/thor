package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_sparse_bool and m3fmt_sparse_omitted_bool.
@(test)
retained_sparse_boolean_array_keeps_omitted_elements_unset :: proc(t: ^testing.T) {
	text := "{2=true}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Integer, span = {1, 1, 2}},
		{kind = .Assign, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 7}},
		{kind = .Close_Brace, span = {1, 7, 8}}, {kind = .EOF, span = {1, 8, 8}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 8}, tokens = {0, 6}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 5}},
		{kind = .Element_List, parent = 2, span = {1, 0, 8}, tokens = {0, 5}},
		{kind = .Element_Value, parent = 3, span = {1, 1, 7}, tokens = {1, 4}},
		{kind = .Literal_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Operator, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 3, 7}, tokens = {3, 4}},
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
	scope, _ := artifact_scope(artifact, 0, .Universe)
	data := (^Retained_Checker_Data)(checker)
	data.universe_scope = scope
	element, _ := retained_typed_basic(artifact, .Bool)
	testing.expect_value(t, retained_universe_constant(data, "true", element, exact_bool(true)), Error.None)
	array, _ := artifact_array(artifact, element, 4)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, expected_type = array,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	if !testing.expect_value(t, value.mode, Addressing_Mode.Constant) ||
	   !testing.expect(t, value.exact != 0) {return}
	stored := data.values[int(value.exact) - 1]
	if !testing.expect_value(t, len(stored.compound_elements), 4) {return}
	for index in ([?]int{0, 1, 3}) {
		testing.expect_value(t, stored.compound_elements[index], Exact_ID(0))
	}
	id := stored.compound_elements[2]
	if !testing.expect(t, id != 0) {return}
	testing.expect_value(t, data.values[int(id) - 1].value.kind, Exact_Kind.Bool)
	testing.expect(t, data.values[int(id) - 1].value.boolean)
}
