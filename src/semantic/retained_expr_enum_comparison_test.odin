package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_enum_comparison.
@(test)
retained_enum_comparison_preserves_named_identity :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "x == y", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Equal, span = {1, 2, 4}, origin = 1},
		{kind = .Identifier, span = {1, 5, 6}, origin = 2}, {kind = .EOF, span = {1, 6, 6}, origin = 3},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Binary_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 2, 4}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 5, 6}, tokens = {2, 3}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for same_type in ([?]bool{true, false}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		base, _ := retained_typed_basic(artifact, .Int)
		enum_type, _ := retained_enum_type(artifact, members, base, description)
		named, _ := artifact_distinct(artifact, enum_type)
		other, _ := artifact_distinct(artifact, enum_type)
		if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		exact, exact_error := retained_store_exact(data, 0, exact_test_int("1"))
		if !testing.expect_value(t, exact_error, Error.None) {return}
		_, left_error := retained_universe_add(data, "x", .Constant, {mode = .Constant, type = named, exact = exact})
		_, right_error := retained_universe_add(data, "y", .Constant, {
			mode = .Constant, type = named if same_type else other, exact = exact,
		})
		if !testing.expect_value(t, left_error, Error.None) ||
		   !testing.expect_value(t, right_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if same_type {
			if !testing.expect_value(t, error, Error.None) {return}
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, true)
			}
			testing.expect_value(t, report.node_total, u64(0))
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
	}
}
