package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3decl_config_override.
@(test)
retained_call_routes_config_by_directive_name :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, covered: bool}{
		{"# config(FEATURE, 1)", true},
		{"# random(FEATURE, 1)", false},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [8]syntax.Token{
			{kind = .Hash, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 2, 8}, origin = 1},
			{kind = .Open_Paren, span = {1, 8, 9}, origin = 2},
			{kind = .Identifier, span = {1, 9, 16}, origin = 3},
			{kind = .Comma, span = {1, 16, 17}, origin = 4},
			{kind = .Integer, span = {1, 18, 19}, origin = 5},
			{kind = .Close_Paren, span = {1, 19, 20}, origin = 6},
			{kind = .EOF, span = {1, 20, 20}, origin = 7},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 20}, tokens = {0, 8}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 20}, tokens = {0, 7}},
			{kind = .Basic_Directive, parent = 2, span = {1, 0, 8}, tokens = {0, 2}},
			{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 2, 8}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 2, span = {1, 8, 20}, tokens = {2, 7}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 9, 16}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 6, span = {1, 18, 19}, tokens = {5, 6}},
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
		definitions := [?]Definition{{"FEATURE", "true"}}
		evaluations := 0
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), options = {definitions = definitions[:]},
			number_reader = {user_data = &evaluations, decode = retained_config_test_number},
			scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, evaluations, 0)
			wrong_used, wrong_used_error := retained_definition_used(checker, 0)
			testing.expect_value(t, wrong_used_error, Error.None)
			testing.expect(t, !wrong_used)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 20}})
		testing.expect_value(t, evaluations, 1)
		used, used_error := retained_definition_used(checker, 0)
		testing.expect_value(t, used_error, Error.None)
		testing.expect(t, used)
		if testing.expect(t, value.exact != 0) {
			exact := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value
			testing.expect_value(t, exact.kind, Exact_Kind.Bool)
			testing.expect(t, exact.boolean)
		}
	}
}
