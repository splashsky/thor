package semantic

import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

@(test)
retained_type_records_nested_declaration_references :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "^T int", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Pointer, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 3, 6}, origin = 2},
		{kind = .EOF, span = {1, 6, 6}, origin = 3},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Pointer_Type, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 3, 6}, tokens = {2, 3}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	state := Return_Failure_Allocator{context.allocator, 10000}
	allocator := mem.Allocator{procedure = return_failure_allocator_proc, data = &state}
	artifact, artifact_error := create_artifact(allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	scope, _ := artifact_scope(artifact, universe, .Package)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	integer, _ := retained_typed_basic(artifact, .Int)
	type_name, _ := artifact_symbol(artifact, "T", scope, .Type_Name, integer, false, {})
	owner, _ := artifact_symbol(artifact, "owner", scope, .Constant, 0, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, retention_owner = owner,
	}
	report: Uncovered_Report
	state.remaining = 0
	_, error := retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.Allocation_Failed)
	count, _ := retention_dependency_count(artifact)
	testing.expect_value(t, count, 0)
	state.remaining = 10000
	_, error = retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.None)
	count, _ = retention_dependency_count(artifact)
	testing.expect_value(t, count, 1)
	dependency, dependency_error := retention_dependency_at(artifact, 0)
	testing.expect_value(t, dependency_error, Error.None)
	testing.expect_value(t, dependency.owner, owner)
	testing.expect_value(t, dependency.symbol, type_name)
	testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Reference)
	testing.expect_value(t, dependency.span, source.Span{1, 1, 2})

	input.node = 4
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	count, _ = retention_dependency_count(artifact)
	testing.expect_value(t, count, 1)
	input.node = 5
	_, error = retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.None)
	count, _ = retention_dependency_count(artifact)
	testing.expect_value(t, count, 1)
	input.node = 4
	input.retention_owner = 0
	_, error = retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.None)
	count, _ = retention_dependency_count(artifact)
	testing.expect_value(t, count, 1)
}
