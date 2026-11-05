package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_explicit_struct_composite_records_dependencies :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "S{x,nil}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Brace, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .Comma, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 7}}, {kind = .Close_Brace, span = {1, 7, 8}},
		{kind = .EOF, span = {1, 8, 8}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 8}, tokens = {0, 7}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 6}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Element_List, parent = 2, span = {1, 1, 8}, tokens = {1, 6}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 4, 7}, tokens = {4, 5}},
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
	file, _ := artifact_scope(artifact, pkg, .File)
	scope, _ := artifact_scope(artifact, file, .Procedure)
	members, _ := artifact_scope(artifact, pkg, .Block)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	integer, _ := retained_typed_basic(artifact, .Int)
	raw, _ := retained_typed_basic(artifact, .Rawptr)
	_, _ = artifact_symbol(artifact, "value", members, .Variable, integer, false, {})
	_, _ = artifact_symbol(artifact, "pointer", members, .Variable, raw, false, {})
	record, record_error := retained_struct_type(artifact, members)
	if !testing.expect_value(t, record_error, Error.None) {return}
	type_symbol, _ := artifact_symbol(artifact, "S", pkg, .Type_Name, record, false, {})
	value_symbol, _ := artifact_symbol(artifact, "x", scope, .Variable, integer, false, {})
	owner, _ := artifact_symbol(artifact, "owner", pkg, .Procedure, 0, false, {})
	if !testing.expect_value(t, retained_register_lexical_operand(checker, value_symbol, .Variable), Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, retention_owner = owner,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	testing.expect_value(t, value.type, record)
	count, count_error := retention_dependency_count(artifact)
	if !testing.expect_value(t, count_error, Error.None) || !testing.expect_value(t, count, 2) {return}
	for expected, index in ([2]Symbol_ID{type_symbol, value_symbol}) {
		dependency, dependency_error := retention_dependency_at(artifact, index)
		testing.expect_value(t, dependency_error, Error.None)
		testing.expect_value(t, dependency.owner, owner)
		testing.expect_value(t, dependency.symbol, expected)
		testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Reference)
	}
}
