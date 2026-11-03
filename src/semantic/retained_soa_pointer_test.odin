package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_soa_pointer_identity_and_layout :: proc(t: ^testing.T) {
	text := "#soa^S"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 4}, origin = 1},
		{kind = .Pointer, span = {1, 4, 5}, origin = 2},
		{kind = .Identifier, span = {1, 5, 6}, origin = 3},
		{kind = .EOF, span = {1, 6, 6}, origin = 4},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 5}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 4}, tokens = {1, 2}},
		{kind = .Pointer_Type, parent = 2, span = {1, 4, 6}, tokens = {2, 4}},
		{kind = .Operator, parent = 5, span = {1, 4, 5}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 5, 6}, tokens = {3, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	members, _ := artifact_scope(artifact, 0, .Block)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, u8_type, false, {})
	record, _ := retained_struct_type(artifact, members)
	soa, soa_error := retained_soa_type(artifact, record, 0, true, context.allocator)
	if !testing.expect_value(t, soa_error, Error.None) {return}
	named, _ := artifact_distinct(artifact, soa)
	scope, _ := artifact_scope(artifact, 0, .File)
	_, _ = artifact_symbol(artifact, "S", scope, .Type_Name, named, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.SOA_Pointer)
	testing.expect_value(t, info.elem_a, named)
	other, other_error := retained_soa_pointer(artifact, named)
	testing.expect_value(t, other_error, Error.None)
	equal, equal_error := types_equal(artifact, resolved, other)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	pointer, _ := artifact_pointer(artifact, named)
	equal, equal_error = types_equal(artifact, resolved, pointer)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	size, alignment, extent_error := type_extent(artifact, resolved, input.description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, alignment, u64(8))
	description_32 := input.description
	description_32.layout.pointer_size = 4
	description_32.layout.int_size = 4
	size, alignment, extent_error = type_extent(artifact, resolved, description_32)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(4))
	nilable, nil_error := retained_nilable(artifact, resolved)
	testing.expect_value(t, nil_error, Error.None)
	testing.expect(t, nilable)
	_, invalid_error := retained_soa_pointer(artifact, record)
	testing.expect_value(t, invalid_error, Error.Invalid_Kind)
	invalid_scope, _ := artifact_scope(artifact, 0, .File)
	_, _ = artifact_symbol(artifact, "S", invalid_scope, .Type_Name, record, false, {})
	input.scope = invalid_scope
	_, uncovered := retained_resolve_type(input, &report)
	testing.expect_value(t, uncovered, Error.Uncovered_Construct)
}
