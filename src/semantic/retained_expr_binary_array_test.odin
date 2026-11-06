package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_integer_array_binary_checks_matching_shapes :: proc(t: ^testing.T) {
	for example in ([?]struct {operator: type_of((syntax.Token{}).kind), other_count: u64, boolean, nested, wide, covered: bool}{
		{.Add, 2, false, false, false, true},
		{.And, 2, false, false, false, true},
		{.Multiply, 2, false, true, false, true},
		{.Add, 3, false, false, false, false},
		{.Add, 2, true, false, false, false},
		{.Add, 2, false, false, true, false},
		{.Remainder, 2, false, false, false, false},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "a+b", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = example.operator, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2},
			{kind = .EOF, span = {1, 3, 3}, origin = 3},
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
		kind := target.Basic_Kind.Int
		if example.boolean {kind = .Bool}
		if example.wide {kind = .I128}
		element, _ := retained_typed_basic(artifact, kind)
		if example.nested {element, _ = artifact_array(artifact, element, 2)}
		left, _ := artifact_array(artifact, element, 2)
		right, _ := artifact_array(artifact, element, example.other_count)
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
		testing.expect_value(t, result.type, left)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, nodes[1].span})
		testing.expect_value(t, result.nonconstant_origin, syntax.Node_ID(2))
	}
}
