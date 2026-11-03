package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_fixed_dynamic_identity_and_extent :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	fixed, error := retained_fixed_dynamic_array(artifact, u8_type, 3)
	if !testing.expect_value(t, error, Error.None) {return}
	copy, _ := retained_fixed_dynamic_array(artifact, u8_type, 3)
	other_count, _ := retained_fixed_dynamic_array(artifact, u8_type, 4)
	array, _ := artifact_array(artifact, u8_type, 3)
	dynamic_array, _ := retained_dynamic_array(artifact, u8_type)
	for example in ([?]struct {id: Type_ID, equal: bool}{
		{copy, true}, {other_count, false}, {array, false}, {dynamic_array, false},
	}) {
		equal, equal_error := types_equal(artifact, fixed, example.id)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	description := target.windows_amd64()
	size, alignment, extent_error := type_extent(artifact, fixed, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, alignment, u64(8))
	empty, _ := retained_fixed_dynamic_array(artifact, u8_type, 0)
	size, alignment, extent_error = type_extent(artifact, empty, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
	description.layout.int_size = 4
	description.layout.basic.machine_int = {4, 4}
	size, alignment, extent_error = type_extent(artifact, fixed, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(4))
	u128_type, _ := retained_typed_basic(artifact, .U128)
	wide, _ := retained_fixed_dynamic_array(artifact, u128_type, 1)
	size, alignment, extent_error = type_extent(artifact, wide, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(32))
	testing.expect_value(t, alignment, u64(16))
	nilable, nil_error := retained_nilable(artifact, fixed)
	testing.expect_value(t, nil_error, Error.None)
	testing.expect(t, !nilable)
	_, invalid := retained_fixed_dynamic_array(artifact, u8_type, u64(max(i64)) + 1)
	testing.expect_value(t, invalid, Error.Invalid_Value)
	huge, _ := retained_fixed_dynamic_array(artifact, u128_type, u64(max(i64)))
	_, _, overflow := type_extent(artifact, huge, description)
	testing.expect_value(t, overflow, Error.Overflow)
}

@(test)
retained_fixed_dynamic_resolves_capacity :: proc(t: ^testing.T) {
	text := "[dynamic;3]u8"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}, origin = 0},
		{kind = .Kw_Dynamic, span = {1, 1, 8}, origin = 1},
		{kind = .Semicolon, span = {1, 8, 9}, origin = 2},
		{kind = .Integer, span = {1, 9, 10}, origin = 3},
		{kind = .Close_Bracket, span = {1, 10, 11}, origin = 4},
		{kind = .Identifier, span = {1, 11, 13}, origin = 5},
		{kind = .EOF, span = {1, 13, 13}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 7}},
		{kind = .Fixed_Dynamic_Array_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 6}},
		{kind = .Type_Parameters, parent = 2, span = {1, 0, 11}, tokens = {0, 5}},
		{kind = .Operator, parent = 3, span = {1, 1, 8}, tokens = {1, 2}},
		{kind = .Operator, parent = 3, span = {1, 8, 9}, tokens = {2, 3}},
		{kind = .Literal_Expression, parent = 3, span = {1, 9, 10}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 11, 13}, tokens = {5, 6}},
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
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {decode = retained_soa_test_number},
	}
	report: Uncovered_Report
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Fixed_Dynamic_Array)
	testing.expect_value(t, info.count, u64(3))
	u8_type, _ := retained_typed_basic(artifact, .U8)
	equal, equal_error := types_equal(artifact, info.elem_a, u8_type)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
}
