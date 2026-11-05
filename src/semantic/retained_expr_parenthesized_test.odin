package semantic

import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_parenthesized_expression_propagates_uncovered_child :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "(f())", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [6]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}},
		{kind = .Identifier, span = {1, 1, 2}, origin = 1},
		{kind = .Open_Paren, span = {1, 2, 3}, origin = 2},
		{kind = .Close_Paren, span = {1, 3, 4}, origin = 3},
		{kind = .Close_Paren, span = {1, 4, 5}, origin = 4},
		{kind = .EOF, span = {1, 5, 5}, origin = 5},
	}

	@(test)
	retained_nonconstant_evidence_requires_unchanged_origin :: proc(t: ^testing.T) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "(x)", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Open_Paren, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 1, 2}, origin = 1},
			{kind = .Close_Paren, span = {1, 2, 3}, origin = 2},
			{kind = .EOF, span = {1, 3, 3}, origin = 3},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 3}, tokens = {0, 4}},
			{kind = .Parenthesized_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		input := Retained_Check_Input{tree = tree}
		operand := Retained_Operand{mode = .Value, provenance = {2, nodes[1].span}, nonconstant_origin = 3}
		proven, error := retained_operand_nonconstant(input, operand, 2)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, proven)
		operand.nonconstant_origin = 2
		proven, error = retained_operand_nonconstant(input, operand, 2)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, !proven)
		operand.nonconstant_origin = 3
		operand.provenance = {3, nodes[2].span}
		proven, error = retained_operand_nonconstant(input, operand, 2)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, !proven)
		operand.provenance = {2, nodes[1].span}
		operand.mode = .Constant
		proven, error = retained_operand_nonconstant(input, operand, 2)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, !proven)
	}
	nodes := [5]syntax.Node{
		{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
		{kind = .Parenthesized_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Call_Expression, parent = 2, span = {1, 1, 4}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 3, span = {1, 2, 4}, tokens = {2, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, scope_error := artifact_scope(artifact, 0, .Package)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, scratch = context.allocator}
	report: Uncovered_Report
	operand, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, report.node_total, u64(1))
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Identifier_Expression)], u64(1))
	testing.expect_value(t, report.node_first[int(syntax.Kind.Identifier_Expression)].start, u64(1))
}
