package semantic

import "../literal"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
retained_literal_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Float || len(output) < 3 {return {}, false, .Invalid_Value}
	output[0], output[1], output[2] = 2, 5, 0
	return literal.Number{kind = .Decimal, base = 10, digits = output[:1], exponent_digits = output[1:3]}, true, .None
}

@(test)
retained_literal_exact_owns_expanded_numeric_value :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "2e50", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Float, span = {1, 0, 4}},
		{kind = .EOF, span = {1, 4, 4}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 2}},
		{kind = .Literal_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		number_reader = {decode = retained_literal_test_number}, scratch = context.allocator,
	}
	report: Uncovered_Report
	value, error := retained_literal_exact(input, &report)
	testing.expect_value(t, error, Error.None)
	output: [128]u8
	formatted, format_error := retained_exact_format(checker, value, 36, output[:], context.allocator)
	testing.expect_value(t, format_error, Error.None)
	testing.expect_value(t, formatted, "200000000000000000000000000000000000000000000000000")
	input.number_reader = {}
	_, missing_reader := retained_literal_exact(input, &report)
	testing.expect_value(t, missing_reader, Error.Invalid_Value)
}
