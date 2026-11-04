package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_array_components.
@(test)
retained_array_component_selectors :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, count: u64, base_mode, result_mode: Addressing_Mode, pointer, alias, covered: bool}{
		{"v.x", 1, .Variable, .Variable, false, false, true},
		{"v.r", 2, .Value, .Value, false, false, true},
		{"v.g", 2, .Variable, .Variable, false, true, true},
		{"v.z", 3, .Value, .Variable, true, false, true},
		{"v.b", 3, .Value, .Value, false, false, true},
		{"v.w", 4, .Variable, .Variable, false, false, true},
		{"v.a", 4, .Value, .Value, false, false, true},
		{"v.y", 1, .Variable, .Invalid, false, false, false},
		{"v.x", 5, .Variable, .Invalid, false, false, false},
		{"v.xy", 4, .Variable, .Invalid, false, false, false},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		end := u64(len(example.text))
		tokens := [4]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Dot, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, end}, origin = 2},
			{kind = .EOF, span = {1, end, end}, origin = 3},
		}
		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 4}},
			{kind = .Selector_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Name, parent = 2, span = {1, 2, end}, tokens = {2, 3}},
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
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		element, _ := retained_typed_basic(artifact, .Int)
		array, array_error := artifact_array(artifact, element, example.count)
		if !testing.expect_value(t, array_error, Error.None) {return}
		if example.alias {array, _ = artifact_alias(artifact, array)}
		if example.pointer {array, _ = artifact_pointer(artifact, array)}
		data := (^Retained_Checker_Data)(checker)
		_, add_error := retained_universe_add(data, "v", .Variable, {mode = example.base_mode, type = array})
		if !testing.expect_value(t, add_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, example.result_mode)
		testing.expect_value(t, value.type, element)
		testing.expect_value(t, value.symbol, Symbol_ID(0))
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, end}})
	}
}
