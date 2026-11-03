package semantic

import "../source"
import "../syntax"
import "core:mem"
import "core:testing"

@(test)
retained_identifier_propagates_reference_allocation_failure :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "T", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}, origin = 1},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	state := Return_Failure_Allocator{context.allocator, 1000}
	allocator := mem.Allocator{procedure = return_failure_allocator_proc, data = &state}
	artifact, artifact_error := create_artifact(allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 32)
	target, _ := artifact_symbol(artifact, "T", scope, .Type_Name, integer, false, {})
	owner, _ := artifact_symbol(artifact, "owner", scope, .Constant, 0, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		scratch = context.allocator, retention_owner = owner,
	}
	report: Uncovered_Report
	state.remaining = 0
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Allocation_Failed)
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 0)
	input.retention_owner = 0
	value, no_owner_error := check_retained_expression(input, &report)
	testing.expect_value(t, no_owner_error, Error.None)
	testing.expect_value(t, value.symbol, target)
	count, _ = retention_dependency_count(artifact)
	testing.expect_value(t, count, 0)
}
