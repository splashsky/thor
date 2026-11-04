package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_quaternion_components.
@(test)
retained_quaternion_component_selectors :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		quaternion, result: target.Basic_Kind,
		base_mode, result_mode: Addressing_Mode,
		pointer, named: bool,
	}{
		{"v.x", .Quaternion64, .F16, .Variable, .Variable, false, false},
		{"v.y", .Quaternion128, .F32, .Value, .Value, false, false},
		{"v.z", .Quaternion256, .F64, .Context, .Context, false, false},
		{"v.w", .Quaternion128, .F32, .Value, .Variable, true, false},
		{"v.x", .Quaternion128, .F32, .Variable, .Variable, false, true},
		{"v.xyz", .Quaternion128, .Invalid, .Variable, .Invalid, false, false},
		{"v.other", .Quaternion128, .Invalid, .Variable, .Invalid, false, false},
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
		type, _ := retained_typed_basic(artifact, example.quaternion)
		if example.named {type, _ = artifact_distinct(artifact, type)}
		if example.pointer {type, _ = artifact_pointer(artifact, type)}
		data := (^Retained_Checker_Data)(checker)
		_, add_error := retained_universe_add(data, "v", .Variable, {mode = example.base_mode, type = type})
		if !testing.expect_value(t, add_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.result == .Invalid {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		basic, basic_error := retained_basic_info(artifact, value.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.typed, example.result)
		testing.expect_value(t, value.mode, example.result_mode)
		testing.expect_value(t, value.symbol, Symbol_ID(0))
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, end}})
	}
}
