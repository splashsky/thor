package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_integer_array_broadcast_requires_matching_scalar :: proc(t: ^testing.T) {
	for example in ([?]struct {scalar_first, mismatch, covered: bool}{
		{covered = true},
		{scalar_first = true, covered = true},
		{mismatch = true},
		{scalar_first = true, mismatch = true},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "a+b", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Add, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2}, {kind = .EOF, span = {1, 3, 3}, origin = 3},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 3}, tokens = {0, 4}},
			{kind = .Binary_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 2, 3}, tokens = {2, 3}},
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
		pkg, _ := artifact_scope(artifact, universe, .Package)
		scope, _ := artifact_scope(artifact, pkg, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		scalar, _ := retained_typed_basic(artifact, .I32 if example.mismatch else .Int)
		array, _ := artifact_array(artifact, integer, 2)
		left, right := array, scalar
		if example.scalar_first {left, right = right, left}
		a, _ := artifact_symbol(artifact, "a", scope, .Variable, left, false, {})
		b, _ := artifact_symbol(artifact, "b", scope, .Variable, right, false, {})
		if !testing.expect_value(t, retained_register_lexical_operand(checker, a, .Variable), Error.None) ||
		   !testing.expect_value(t, retained_register_lexical_operand(checker, b, .Variable), Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.type, array)
		testing.expect_value(t, result.nonconstant_origin, syntax.Node_ID(2))
	}
}
