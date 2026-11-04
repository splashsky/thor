package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3stmt_optional_return_boolean.
@(test)
retained_optional_return_checks_boolean_results :: proc(t: ^testing.T) {
	for example in ([?]struct {
		status, result: target.Basic_Kind,
		untyped, multiple, named: bool,
		error: Error,
	}{
		{.Bool, .Bool, true, false, false, .None},
		{.B32, .Bool, false, false, false, .None},
		{.Bool, .B8, false, true, true, .None},
		{.Bool, .Bool, false, true, false, .Uncovered_Construct},
		{.Bool, .Int, false, false, false, .Uncovered_Construct},
	}) {
		text := "b or_return"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [3]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Kw_Or_Return, span = {1, 2, 11}, origin = 1},
			{kind = .EOF, span = {1, 11, 11}, origin = 2},
		}
		nodes := [7]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 3}},
			{kind = .Procedure_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 2}},
			{kind = .Expression_Statement, parent = 2, span = {1, 0, 11}, tokens = {0, 2}},
			{kind = .Expression_List, parent = 3, span = {1, 0, 11}, tokens = {0, 2}},
			{kind = .Or_Return_Expression, parent = 4, span = {1, 0, 11}, tokens = {0, 2}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 5, span = {1, 2, 11}, tokens = {1, 2}},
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
		scope, _ := artifact_scope(artifact, universe, .Procedure)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		result_type, _ := retained_typed_basic(artifact, example.result)
		if example.multiple {
			integer, _ := retained_typed_basic(artifact, .Int)
			name := "value" if example.named else ""
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, name, integer, {}), Error.None)
		}
		name := "success" if example.named else ""
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, name, result_type, {}), Error.None)
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) ||
		   !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		status, _ := retained_typed_basic(artifact, example.status)
		operand := Retained_Operand{mode = .Variable, type = status}
		kind := Symbol_Kind.Variable
		if example.untyped {
			operand.type, _ = retained_untyped_basic(artifact, .Bool)
			operand.exact, _ = retained_store_exact((^Retained_Checker_Data)(checker), 0, exact_bool(true))
			operand.mode, kind = .Constant, .Constant
		}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "b", kind, operand)
		if !testing.expect_value(t, add_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
			enclosing_procedure = signature, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
	}
}
