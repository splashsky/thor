package semantic

import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_enclosing_procedure_requires_retained_signature :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [1]syntax.Token{{kind = .EOF, span = {1, 0, 0}}}
	nodes := [1]syntax.Node{{kind = .File, span = {1, 0, 0}, tokens = {0, 1}}}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, params, .Block)
	signature, signature_error := retained_proc_type(artifact, params, results, "")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	integer, integer_error := retained_typed_basic(artifact, .Int)
	if !testing.expect_value(t, integer_error, Error.None) {return}
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 1,
		snapshot = snapshot, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, error := retained_check_node(input, &report)
	testing.expect_value(t, error, Error.None)
	input.enclosing_procedure = signature
	_, error = retained_check_node(input, &report)
	testing.expect_value(t, error, Error.None)
	input.enclosing_procedure = integer
	_, error = retained_check_node(input, &report)
	testing.expect_value(t, error, Error.Invalid_Type)
	input.enclosing_procedure = Type_ID(999)
	_, error = retained_check_node(input, &report)
	testing.expect_value(t, error, Error.Invalid_Type)
}
