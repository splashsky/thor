package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_multi_return_single.
@(test)
retained_conditional_does_not_accept_tuple_as_one_value :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, operator: type_of((syntax.Token{}).kind), operator_end: u64}{
		{"t when true else t", .Kw_When, 6},
		{"t if   true else t", .Kw_If, 4},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = example.operator, span = {1, 2, example.operator_end}, origin = 1},
			{kind = .Identifier, span = {1, 7, 11}, origin = 2},
			{kind = .Kw_Else, span = {1, 12, 16}, origin = 3},
			{kind = .Identifier, span = {1, 17, 18}, origin = 4},
			{kind = .EOF, span = {1, 18, 18}, origin = 5},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 18}, tokens = {0, 6}},
			{kind = .Conditional_Expression, parent = 1, span = {1, 0, 18}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 2, span = tokens[0].span, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = tokens[1].span, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = tokens[2].span, tokens = {2, 3}},
			{kind = .Operator, parent = 2, span = tokens[3].span, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 2, span = tokens[4].span, tokens = {4, 5}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		tuple, tuple_error := artifact_tuple(artifact, []Tuple_Element{{integer, ""}, {integer, ""}})
		if !testing.expect_value(t, tuple_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		_, add_error := retained_universe_add(data, "t", .Variable, {mode = .Value, type = tuple})
		if !testing.expect_value(t, add_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		_, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}
