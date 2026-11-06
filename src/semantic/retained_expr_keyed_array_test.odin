package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_array_key_ranges and m3fmt_array_key_sparse.
@(test)
retained_keyed_array_preserves_element_order :: proc(t: ^testing.T) {
	text := "{2..<4=7,0..=1=3}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Integer, span = {1, 1, 2}},
		{kind = .Range_Half, span = {1, 2, 5}}, {kind = .Integer, span = {1, 5, 6}},
		{kind = .Assign, span = {1, 6, 7}}, {kind = .Integer, span = {1, 7, 8}},
		{kind = .Comma, span = {1, 8, 9}}, {kind = .Integer, span = {1, 9, 10}},
		{kind = .Range_Full, span = {1, 10, 13}}, {kind = .Integer, span = {1, 13, 14}},
		{kind = .Assign, span = {1, 14, 15}}, {kind = .Integer, span = {1, 15, 16}},
		{kind = .Close_Brace, span = {1, 16, 17}}, {kind = .EOF, span = {1, 17, 17}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 17}, tokens = {0, 14}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 17}, tokens = {0, 13}},
		{kind = .Element_List, parent = 2, span = {1, 0, 17}, tokens = {0, 13}},
		{kind = .Element_Value, parent = 3, span = {1, 1, 8}, tokens = {1, 6}},
		{kind = .Range_Expression, parent = 4, span = {1, 1, 6}, tokens = {1, 4}},
		{kind = .Literal_Expression, parent = 5, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Operator, parent = 5, span = {1, 2, 5}, tokens = {2, 3}},
		{kind = .Literal_Expression, parent = 5, span = {1, 5, 6}, tokens = {3, 4}},
		{kind = .Operator, parent = 4, span = {1, 6, 7}, tokens = {4, 5}},
		{kind = .Literal_Expression, parent = 4, span = {1, 7, 8}, tokens = {5, 6}},
		{kind = .Element_Value, parent = 3, span = {1, 9, 16}, tokens = {7, 12}},
		{kind = .Range_Expression, parent = 11, span = {1, 9, 14}, tokens = {7, 10}},
		{kind = .Literal_Expression, parent = 12, span = {1, 9, 10}, tokens = {7, 8}},
		{kind = .Operator, parent = 12, span = {1, 10, 13}, tokens = {8, 9}},
		{kind = .Literal_Expression, parent = 12, span = {1, 13, 14}, tokens = {9, 10}},
		{kind = .Operator, parent = 11, span = {1, 14, 15}, tokens = {10, 11}},
		{kind = .Literal_Expression, parent = 11, span = {1, 15, 16}, tokens = {11, 12}},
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
	element, _ := retained_typed_basic(artifact, .U8)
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
	data := (^Retained_Checker_Data)(checker)
	stored := data.values[int(value.exact) - 1]
	if !testing.expect_value(t, len(stored.compound_elements), 4) {return}
	for expected, index in ([?]string{"3", "3", "7", "7"}) {
		id := stored.compound_elements[index]
		testing.expect_value(t, data.values[int(id) - 1].value.components[0].text, expected)
	}
	input.expected_type, _ = artifact_array(artifact, element, 5)
	value, error = check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	stored = data.values[int(value.exact) - 1]
	if !testing.expect_value(t, len(stored.compound_elements), 5) {return}
	for expected, index in ([?]string{"3", "3", "7", "7"}) {
		id := stored.compound_elements[index]
		testing.expect_value(t, data.values[int(id) - 1].value.components[0].text, expected)
	}
	testing.expect_value(t, stored.compound_elements[4], Exact_ID(0))
}
