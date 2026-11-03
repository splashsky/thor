package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_type_resolves_recursive_names_through_wrappers :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "[]^T", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}, origin = 0},
		{kind = .Close_Bracket, span = {1, 1, 2}, origin = 1},
		{kind = .Pointer, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 3, 4}, origin = 3},
		{kind = .EOF, span = {1, 4, 4}, origin = 4},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
		{kind = .Slice_Type, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
		{kind = .Type_Parameters, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Pointer_Type, parent = 2, span = {1, 2, 4}, tokens = {2, 4}},
		{kind = .Operator, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	named, named_error := artifact_reserve_named(artifact)
	if !testing.expect_value(t, named_error, Error.None) {return}
	_, symbol_error := artifact_symbol(artifact, "T", pkg, .Type_Name, named, false, {1, 3, 4})
	if !testing.expect_value(t, symbol_error, Error.None) {return}
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	report: Uncovered_Report
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	actual, resolve_error := retained_resolve_type(input, &report)
	testing.expect_value(t, resolve_error, Error.None)
	pointer, _ := artifact_pointer(artifact, named)
	expected, _ := artifact_slice(artifact, pointer)
	equal, equal_error := types_equal(artifact, actual, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, report.node_total, u64(0))
	multi_snapshot, multi_source_error := source.create_snapshot(2, "other.odin", "[^]T", context.allocator)
	if !testing.expect_value(t, multi_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&multi_snapshot)
	multi_tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {2, 0, 1}, origin = 0},
		{kind = .Pointer, span = {2, 1, 2}, origin = 1},
		{kind = .Close_Bracket, span = {2, 2, 3}, origin = 2},
		{kind = .Identifier, span = {2, 3, 4}, origin = 3},
		{kind = .EOF, span = {2, 4, 4}, origin = 4},
	}
	multi_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 4}, tokens = {0, 5}},
		{kind = .Multi_Pointer_Type, parent = 1, span = {2, 0, 4}, tokens = {0, 4}},
		{kind = .Type_Parameters, parent = 2, span = {2, 0, 3}, tokens = {0, 3}},
		{kind = .Operator, parent = 3, span = {2, 1, 2}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {2, 3, 4}, tokens = {3, 4}},
	}
	multi_tree, multi_tree_error := syntax.create_tree(multi_snapshot, multi_tokens[:], multi_nodes[:], context.allocator)
	if !testing.expect_value(t, multi_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&multi_tree)
	multi_input := input
	multi_input.snapshot = multi_snapshot
	multi_input.tree = multi_tree
	multi_input.scope, _ = artifact_scope(artifact, pkg, .File)
	multi_actual, multi_error := retained_resolve_type(multi_input, &report)
	testing.expect_value(t, multi_error, Error.None)
	multi_expected, _ := artifact_multi_pointer(artifact, named)
	multi_equal, multi_equal_error := types_equal(artifact, multi_actual, multi_expected)
	testing.expect_value(t, multi_equal_error, Error.None)
	testing.expect(t, multi_equal)
	_, _ = artifact_symbol(artifact, "T", file, .Variable, 0, false, {1, 3, 4})
	_, shadowed_error := retained_resolve_type(input, &report)
	testing.expect_value(t, shadowed_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Identifier_Expression)], u64(1))
	testing.expect_value(t, report.node_first[int(syntax.Kind.Identifier_Expression)], nodes[5].span)
}
