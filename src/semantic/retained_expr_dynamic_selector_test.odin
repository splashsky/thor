package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_dynamic_allocator_selector and m3expr_map_allocator_selector.
@(test)
retained_dynamic_allocator_selector :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "v.allocator", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [4]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 11}, origin = 2}, {kind = .EOF, span = {1, 11, 11}, origin = 3},
	}
	nodes := [5]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 4}},
		{kind = .Selector_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Name, parent = 2, span = {1, 2, 11}, tokens = {2, 3}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for example in ([?]struct {mode, expected: Addressing_Mode, pointer, named, is_map: bool}{
		{.Variable, .Variable, false, false, false},
		{.Value, .Value, false, true, false},
		{.Value, .Variable, true, true, false},
		{.Variable, .Variable, false, false, true},
		{.Value, .Value, false, true, true},
		{.Value, .Variable, true, true, true},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		runtime, _ := artifact_scope(artifact, universe, .Package)
		members, _ := artifact_scope(artifact, runtime, .Block)
		allocator_type, _ := retained_struct_type(artifact, members)
		_, _ = artifact_symbol(artifact, "Allocator", runtime, .Type_Name, allocator_type, false, {})
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		element, _ := retained_typed_basic(artifact, .Int)
		array, _ := retained_dynamic_array(artifact, element)
		if example.is_map {array, _ = artifact_map(artifact, element, element)}
		if example.named {array, _ = artifact_distinct(artifact, array)}
		if example.pointer {array, _ = artifact_pointer(artifact, array)}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "v", .Variable, {mode = example.mode, type = array})
		if !testing.expect_value(t, add_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, runtime_scope = runtime,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, example.expected)
		testing.expect_value(t, value.type, allocator_type)
		testing.expect_value(t, value.symbol, Symbol_ID(0))
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 11}})
		input.runtime_scope = 0
		_, missing_error := check_retained_expression(input, &report)
		testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	}
}
