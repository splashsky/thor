package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package", require_results)
retained_test_union :: proc(artifact: Artifact, variants: []Type_ID) -> (Type_ID, Error) {
	members, error := artifact_scope(artifact, 0, .Block)
	if error != .None {return 0, error}
	for variant in variants {
		if add_error := retained_union_add(artifact, members, variant, {}); add_error != .None {
			return 0, add_error
		}
	}
	return retained_union_type(artifact, members)
}

@(test)
retained_union_identity_and_layout :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	first, first_error := retained_test_union(artifact, []Type_ID{u32_type, u8_type})
	if !testing.expect_value(t, first_error, Error.None) {return}
	second, _ := retained_test_union(artifact, []Type_ID{u32_type, u8_type})
	reordered, _ := retained_test_union(artifact, []Type_ID{u8_type, u32_type})
	equal, _ := types_equal(artifact, first, second)
	testing.expect(t, equal)
	equal, _ = types_equal(artifact, first, reordered)
	testing.expect(t, !equal)
	named_first, _ := artifact_reserve_named(artifact)
	named_second, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, named_first, first), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, named_second, second), Error.None)
	equal, _ = types_equal(artifact, named_first, named_second)
	testing.expect(t, !equal)
	_, duplicate := retained_test_union(artifact, []Type_ID{u32_type, u32_type})
	testing.expect_value(t, duplicate, Error.Invalid_Value)
	pointer, _ := artifact_pointer(artifact, u32_type)
	pointer_union, _ := retained_test_union(artifact, []Type_ID{pointer})
	size, alignment, extent_error := type_extent(artifact, pointer_union, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
	rawptr, _ := retained_typed_basic(artifact, .Rawptr)
	raw_union, _ := retained_test_union(artifact, []Type_ID{rawptr})
	size, alignment, extent_error = type_extent(artifact, raw_union, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
	array, _ := artifact_array(artifact, u8_type, 7)
	tagged, _ := retained_test_union(artifact, []Type_ID{array, u32_type})
	size, alignment, extent_error = type_extent(artifact, tagged, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(12))
	testing.expect_value(t, alignment, u64(4))
	empty, _ := retained_test_union(artifact, nil)
	size, alignment, extent_error = type_extent(artifact, empty, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(0))
	testing.expect_value(t, alignment, u64(1))
}

@(test)
retained_type_resolves_union_variants :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "union {u32, ^u8}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Union, span = {1, 0, 5}, origin = 0},
		{kind = .Open_Brace, span = {1, 6, 7}, origin = 1},
		{kind = .Identifier, span = {1, 7, 10}, origin = 2},
		{kind = .Comma, span = {1, 10, 11}, origin = 3},
		{kind = .Pointer, span = {1, 12, 13}, origin = 4},
		{kind = .Identifier, span = {1, 13, 15}, origin = 5},
		{kind = .Close_Brace, span = {1, 15, 16}, origin = 6},
		{kind = .EOF, span = {1, 16, 16}, origin = 7},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 16}, tokens = {0, 8}},
		{kind = .Union_Type, parent = 1, span = {1, 0, 16}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 6, 16}, tokens = {1, 7}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 7, 10}, tokens = {2, 3}},
		{kind = .Pointer_Type, parent = 4, span = {1, 12, 15}, tokens = {4, 6}},
		{kind = .Operator, parent = 6, span = {1, 12, 13}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 13, 15}, tokens = {5, 6}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "u32", scope, .Type_Name, u32_type, false, {1, 7, 10})
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, u8_type, false, {1, 13, 15})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	pointer, _ := artifact_pointer(artifact, u8_type)
	expected, expected_error := retained_test_union(artifact, []Type_ID{u32_type, pointer})
	if !testing.expect_value(t, expected_error, Error.None) {return}
	equal, equal_error := types_equal(artifact, resolved, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, report.node_total, u64(0))
	duplicate_scope, _ := artifact_scope(artifact, 0, .File)
	_, _ = artifact_symbol(artifact, "u32", duplicate_scope, .Type_Name, pointer, false, {1, 7, 10})
	_, _ = artifact_symbol(artifact, "u8", duplicate_scope, .Type_Name, u8_type, false, {1, 13, 15})
	input.scope = duplicate_scope
	_, duplicate_error := retained_resolve_type(input, &report)
	testing.expect_value(t, duplicate_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Pointer_Type)], u64(1))
}
