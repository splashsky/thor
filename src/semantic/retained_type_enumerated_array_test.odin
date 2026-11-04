package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_enumerated_array_identity_and_bounds :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	base, _ := retained_typed_basic(artifact, .I8)
	element, _ := retained_typed_basic(artifact, .U16)
	members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, members, base, description)
	for item in ([?]struct {name, value: string}{{"A", "-2"}, {"B", "-1"}, {"C", "0"}}) {
		_, add_error := retained_enum_add(artifact, enum_type, 0, item.name, exact_test_int(item.value), false, {}, description, context.allocator)
		testing.expect_value(t, add_error, Error.None)
	}
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	index, _ := artifact_distinct(artifact, enum_type)
	other_index, _ := artifact_distinct(artifact, enum_type)
	array, error := retained_enumerated_array(artifact, element, index, context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	copy, _ := retained_enumerated_array(artifact, element, index, context.allocator)
	sparse, _ := retained_enumerated_array(artifact, element, index, context.allocator, true)
	other, _ := retained_enumerated_array(artifact, element, other_index, context.allocator)
	plain, _ := artifact_array(artifact, element, 3)
	for example in ([?]struct {id: Type_ID, equal: bool}{
		{copy, true}, {sparse, false}, {other, false}, {plain, false},
	}) {
		equal, equal_error := types_equal(artifact, array, example.id)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	size, alignment, extent_error := type_extent(artifact, array, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(6))
	testing.expect_value(t, alignment, u64(2))
	nilable, nil_error := retained_nilable(artifact, array)
	testing.expect_value(t, nil_error, Error.None)
	testing.expect(t, !nilable)
	empty_members, _ := artifact_scope(artifact, 0, .Block)
	empty_enum, _ := retained_enum_type(artifact, empty_members, base, description)
	testing.expect_value(t, retained_enum_finish(artifact, empty_enum), Error.None)
	empty, empty_error := retained_enumerated_array(artifact, element, empty_enum, context.allocator)
	testing.expect_value(t, empty_error, Error.None)
	size, alignment, extent_error = type_extent(artifact, empty, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(0))
	testing.expect_value(t, alignment, u64(2))
	blank_members, _ := artifact_scope(artifact, 0, .Block)
	blank_enum, _ := retained_enum_type(artifact, blank_members, base, description)
	for item in ([?]struct {name, value: string}{{"A", "0"}, {"_", "1"}, {"B", "2"}}) {
		_, add_error := retained_enum_add(artifact, blank_enum, 0, item.name, exact_test_int(item.value), false, {}, description, context.allocator)
		testing.expect_value(t, add_error, Error.None)
	}
	testing.expect_value(t, retained_enum_finish(artifact, blank_enum), Error.None)
	_, blank_error := retained_enumerated_array(artifact, element, blank_enum, context.allocator)
	testing.expect_value(t, blank_error, Error.Invalid_Value)
	_, blank_sparse_error := retained_enumerated_array(artifact, element, blank_enum, context.allocator, true)
	testing.expect_value(t, blank_sparse_error, Error.None)
	wide_members, _ := artifact_scope(artifact, 0, .Block)
	wide_base, _ := retained_typed_basic(artifact, .I64)
	wide_enum, _ := retained_enum_type(artifact, wide_members, wide_base, description)
	for item in ([?]struct {name, value: string}{{"Min", "-9223372036854775808"}, {"Max", "9223372036854775807"}}) {
		_, add_error := retained_enum_add(artifact, wide_enum, 0, item.name, exact_test_int(item.value), false, {}, description, context.allocator)
		testing.expect_value(t, add_error, Error.None)
	}
	testing.expect_value(t, retained_enum_finish(artifact, wide_enum), Error.None)
	_, wide_error := retained_enumerated_array(artifact, element, wide_enum, context.allocator, true)
	testing.expect_value(t, wide_error, Error.Overflow)
}

// Reference: m3_type_deep_enumerated_array_identity.
@(test)
retained_deep_enumerated_array_identity_and_comparability :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, members, integer, description)
	_, add_error := retained_enum_add(artifact, enum_type, 0, "A", exact_test_int("0"), false, {}, description, context.allocator)
	if !testing.expect_value(t, add_error, Error.None) {return}
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	index, _ := artifact_distinct(artifact, enum_type)
	other_index, _ := artifact_distinct(artifact, enum_type)
	left, right, different, different_index, different_sparse := integer, integer, boolean, integer, integer
	noncomparable, _ := artifact_slice(artifact, integer)
	for i in 0..<1024 {
		left, _ = retained_enumerated_array(artifact, left, index, context.allocator)
		right, _ = retained_enumerated_array(artifact, right, index, context.allocator)
		if i == 64 {right, _ = artifact_alias(artifact, right)}
		different, _ = retained_enumerated_array(artifact, different, index, context.allocator)
		array_index := other_index if i == 64 else index
		different_index, _ = retained_enumerated_array(artifact, different_index, array_index, context.allocator)
		different_sparse, _ = retained_enumerated_array(artifact, different_sparse, index, context.allocator, i == 64)
		noncomparable, _ = retained_enumerated_array(artifact, noncomparable, index, context.allocator)
		if i == 64 {
			left, _ = artifact_array(artifact, left, 1)
			right, _ = artifact_array(artifact, right, 1)
			different, _ = artifact_array(artifact, different, 1)
			different_index, _ = artifact_array(artifact, different_index, 1)
			different_sparse, _ = artifact_array(artifact, different_sparse, 1)
			noncomparable, _ = artifact_array(artifact, noncomparable, 1)
		}
	}
	for example in ([?]struct {other: Type_ID, equal: bool}{
		{right, true}, {different, false}, {different_index, false}, {different_sparse, false},
	}) {
		equal, equal_error := types_equal(artifact, left, example.other)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	assignable, assign_error := retained_type_assignable(artifact, left, right)
	testing.expect_value(t, assign_error, Error.None)
	testing.expect(t, assignable)
	left_proc, _ := retained_assign_test_proc(artifact, left, 0, "")
	right_proc, _ := retained_assign_test_proc(artifact, right, 0, "")
	different_proc, _ := retained_assign_test_proc(artifact, different_index, 0, "")
	params, _, shape_error := proc_shape_match(artifact, left_proc, right_proc)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, params)
	params, _, shape_error = proc_shape_match(artifact, left_proc, different_proc)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, !params)
	comparable, comparable_error := retained_type_comparable(artifact, left)
	testing.expect_value(t, comparable_error, Error.None)
	testing.expect(t, comparable)
	comparable, comparable_error = retained_type_comparable_proven(artifact, left, true, 0)
	testing.expect_value(t, comparable_error, Error.None)
	testing.expect(t, comparable)
	comparable, comparable_error = retained_type_comparable(artifact, noncomparable)
	testing.expect_value(t, comparable_error, Error.None)
	testing.expect(t, !comparable)
	corrupt, _ := retained_enumerated_array(artifact, integer, index, context.allocator)
	(^Artifact_Data)(artifact).types[int(corrupt) - 1].elem_b = corrupt
	_, corrupt_error := retained_type_assignable(artifact, corrupt, corrupt)
	testing.expect_value(t, corrupt_error, Error.Uncovered_Construct)
}

@(test)
retained_sparse_enumerated_array_resolves_type :: proc(t: ^testing.T) {
	text := "#sparse[E]u8"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 7}, origin = 1},
		{kind = .Open_Bracket, span = {1, 7, 8}, origin = 2},
		{kind = .Identifier, span = {1, 8, 9}, origin = 3},
		{kind = .Close_Bracket, span = {1, 9, 10}, origin = 4},
		{kind = .Identifier, span = {1, 10, 12}, origin = 5},
		{kind = .EOF, span = {1, 12, 12}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 12}, tokens = {0, 7}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 12}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 7}, tokens = {1, 2}},
		{kind = .Array_Type, parent = 2, span = {1, 7, 12}, tokens = {2, 6}},
		{kind = .Type_Parameters, parent = 5, span = {1, 7, 10}, tokens = {2, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 8, 9}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 10, 12}, tokens = {5, 6}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	base, _ := retained_typed_basic(artifact, .I8)
	element, _ := retained_typed_basic(artifact, .U8)
	members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, members, base, description)
	_, _ = retained_enum_add(artifact, enum_type, 0, "A", exact_test_int("-2"), false, {}, description, context.allocator)
	_, _ = retained_enum_add(artifact, enum_type, 0, "B", exact_test_int("0"), false, {}, description, context.allocator)
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	index, _ := artifact_distinct(artifact, enum_type)
	scope, _ := artifact_scope(artifact, 0, .File)
	_, _ = artifact_symbol(artifact, "E", scope, .Type_Name, index, false, {})
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, element, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Enumerated_Array)
	testing.expect_value(t, info.elem_b, index)
	testing.expect_value(t, info.count, u64(3))
	testing.expect(t, info.retained_enum_array_sparse)
	input.node = 5
	_, dense_error := retained_resolve_type(input, &report)
	testing.expect_value(t, dense_error, Error.Uncovered_Construct)
	dense_members, _ := artifact_scope(artifact, 0, .Block)
	dense_enum, _ := retained_enum_type(artifact, dense_members, base, description)
	for item in ([?]struct {name, value: string}{{"A", "-2"}, {"B", "-1"}, {"C", "0"}}) {
		_, add_error := retained_enum_add(artifact, dense_enum, 0, item.name, exact_test_int(item.value), false, {}, description, context.allocator)
		testing.expect_value(t, add_error, Error.None)
	}
	testing.expect_value(t, retained_enum_finish(artifact, dense_enum), Error.None)
	dense_index, _ := artifact_distinct(artifact, dense_enum)
	dense_scope, _ := artifact_scope(artifact, 0, .File)
	_, _ = artifact_symbol(artifact, "E", dense_scope, .Type_Name, dense_index, false, {})
	_, _ = artifact_symbol(artifact, "u8", dense_scope, .Type_Name, element, false, {})
	input.scope = dense_scope
	resolved, error = retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error = type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.elem_b, dense_index)
	testing.expect_value(t, info.count, u64(3))
	testing.expect(t, !info.retained_enum_array_sparse)
}
