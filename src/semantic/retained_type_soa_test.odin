package semantic

import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_soa_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Integer || len(output) == 0 {return {}, false, .Invalid_Value}
	output[0] = 3
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

@(test)
retained_soa_identity_layout_and_validation :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, u8_type, false, {})
	_, _ = artifact_symbol(artifact, "y", members, .Variable, u32_type, false, {})
	record, _ := retained_struct_type(artifact, members)
	named, _ := artifact_distinct(artifact, record)
	fixed, error := retained_soa_type(artifact, named, 3, false, context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	copy, _ := retained_soa_type(artifact, named, 3, false, context.allocator)
	other_count, _ := retained_soa_type(artifact, named, 4, false, context.allocator)
	slice, slice_error := retained_soa_type(artifact, named, 0, true, context.allocator)
	if !testing.expect_value(t, slice_error, Error.None) {return}
	anonymous, _ := retained_soa_type(artifact, record, 3, false, context.allocator)
	x_array, _ := artifact_array(artifact, u8_type, 3)
	y_array, _ := artifact_array(artifact, u32_type, 3)
	plain_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", plain_members, .Variable, x_array, false, {})
	_, _ = artifact_symbol(artifact, "y", plain_members, .Variable, y_array, false, {})
	plain, _ := retained_struct_type(artifact, plain_members)
	for example in ([?]struct {other: Type_ID, equal: bool}{
		{copy, true}, {other_count, false}, {slice, false}, {anonymous, false}, {plain, false},
	}) {
		equal, equal_error := types_equal(artifact, fixed, example.other)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	description := target.windows_amd64()
	size, alignment, extent_error := type_extent(artifact, fixed, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, alignment, u64(4))
	size, alignment, extent_error = type_extent(artifact, slice, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(24))
	testing.expect_value(t, alignment, u64(8))
	description.layout.pointer_size = 4
	description.layout.int_size = 4
	description.layout.basic.pointer = {4, 4}
	description.layout.basic.machine_int = {4, 4}
	size, alignment, extent_error = type_extent(artifact, slice, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(12))
	testing.expect_value(t, alignment, u64(4))
	nilable, nil_error := retained_nilable(artifact, fixed)
	testing.expect_value(t, nil_error, Error.None)
	testing.expect(t, !nilable)
	nilable, nil_error = retained_nilable(artifact, slice)
	testing.expect_value(t, nil_error, Error.None)
	testing.expect(t, nilable)
	short_array, _ := artifact_array(artifact, u16_type, 2)
	array_soa, array_error := retained_soa_type(artifact, short_array, 3, false, context.allocator)
	if !testing.expect_value(t, array_error, Error.None) {return}
	size, alignment, extent_error = type_extent(artifact, array_soa, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(12))
	testing.expect_value(t, alignment, u64(2))
	for element in ([?]Type_ID{u8_type, fixed}) {
		_, error = retained_soa_type(artifact, element, 3, false, context.allocator)
		testing.expect_value(t, error, Error.Invalid_Kind)
	}
	long_array, _ := artifact_array(artifact, u16_type, 5)
	_, error = retained_soa_type(artifact, long_array, 3, false, context.allocator)
	testing.expect_value(t, error, Error.Invalid_Kind)
	_, error = retained_soa_type(artifact, named, u64(max(i32)) + 1, false, context.allocator)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = retained_soa_type(artifact, named, 3, true, context.allocator)
	testing.expect_value(t, error, Error.Invalid_Value)
	reserved_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "Base_Type", reserved_members, .Variable, u8_type, false, {})
	reserved_record, _ := retained_struct_type(artifact, reserved_members)
	_, error = retained_soa_type(artifact, reserved_record, 3, false, context.allocator)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = retained_lookup_field(artifact, fixed, "x", target.windows_amd64(), context.allocator)
	testing.expect_value(t, error, Error.Invalid_Kind)
}

@(test)
retained_soa_resolves_fixed_syntax :: proc(t: ^testing.T) {
	text := "#soa #soa[3]S"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 4}, origin = 1},
		{kind = .Hash, span = {1, 5, 6}, origin = 2},
		{kind = .Identifier, span = {1, 6, 9}, origin = 3},
		{kind = .Open_Bracket, span = {1, 9, 10}, origin = 4},
		{kind = .Integer, span = {1, 10, 11}, origin = 5},
		{kind = .Close_Bracket, span = {1, 11, 12}, origin = 6},
		{kind = .Identifier, span = {1, 12, 13}, origin = 7},
		{kind = .EOF, span = {1, 13, 13}, origin = 8},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 9}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 13}, tokens = {0, 8}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 4}, tokens = {1, 2}},
		{kind = .Type_Directive, parent = 2, span = {1, 5, 13}, tokens = {2, 8}},
		{kind = .Operator, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 5, span = {1, 6, 9}, tokens = {3, 4}},
		{kind = .Array_Type, parent = 5, span = {1, 9, 13}, tokens = {4, 8}},
		{kind = .Type_Parameters, parent = 8, span = {1, 9, 12}, tokens = {4, 7}},
		{kind = .Literal_Expression, parent = 9, span = {1, 10, 11}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 12, 13}, tokens = {7, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	members, _ := artifact_scope(artifact, 0, .Block)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, u8_type, false, {})
	record, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "S", scope, .Type_Name, record, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		number_reader = {decode = retained_soa_test_number},
	}
	report: Uncovered_Report
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect(t, info.retained_soa && !info.retained_soa_slice)
	testing.expect_value(t, info.count, u64(3))
}

@(test)
retained_soa_resolves_slice_syntax :: proc(t: ^testing.T) {
	text := "#soa[]S"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 4}, origin = 1},
		{kind = .Open_Bracket, span = {1, 4, 5}, origin = 2},
		{kind = .Close_Bracket, span = {1, 5, 6}, origin = 3},
		{kind = .Identifier, span = {1, 6, 7}, origin = 4},
		{kind = .EOF, span = {1, 7, 7}, origin = 5},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 7}, tokens = {0, 6}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 7}, tokens = {0, 5}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 4}, tokens = {1, 2}},
		{kind = .Slice_Type, parent = 2, span = {1, 4, 7}, tokens = {2, 5}},
		{kind = .Type_Parameters, parent = 5, span = {1, 4, 6}, tokens = {2, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 6, 7}, tokens = {4, 5}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	members, _ := artifact_scope(artifact, 0, .Block)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, u8_type, false, {})
	record, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "S", scope, .Type_Name, record, false, {})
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
	testing.expect(t, info.retained_soa && info.retained_soa_slice)
	testing.expect_value(t, info.count, u64(0))
}
