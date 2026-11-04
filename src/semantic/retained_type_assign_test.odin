package semantic

import "../target"
import "core:testing"

@(private="package", require_results)
retained_assign_test_proc :: proc(artifact: Artifact, parameter, result: Type_ID, convention: string) -> (Type_ID, Error) {
	params, params_error := artifact_scope(artifact, 0, .Block)
	if params_error != .None {return 0, params_error}
	results, results_error := artifact_scope(artifact, 0, .Block)
	if results_error != .None {return 0, results_error}
	if parameter != 0 {
		if error := retained_proc_add(artifact, params, results, false, "", parameter, {}); error != .None {return 0, error}
	}
	if result != 0 {
		if error := retained_proc_add(artifact, params, results, true, "", result, {}); error != .None {return 0, error}
	}
	return retained_proc_type(artifact, params, results, convention)
}

// Reference: m3_type_assignable and m3_type_assignable_convention.
@(test)
retained_type_assignability_for_typed_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	string_type, _ := retained_typed_basic(artifact, .String)
	raw, _ := retained_typed_basic(artifact, .Rawptr)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	floating, _ := retained_typed_basic(artifact, .F32)
	complex, _ := retained_typed_basic(artifact, .Complex64)
	named, _ := artifact_distinct(artifact, integer)
	other_named, _ := artifact_distinct(artifact, integer)
	alias, _ := artifact_alias(artifact, named)
	pointer, _ := artifact_pointer(artifact, integer)
	multi, _ := artifact_multi_pointer(artifact, integer)
	named_pointer, _ := artifact_distinct(artifact, pointer)
	named_multi, _ := artifact_distinct(artifact, multi)
	other_pointer, _ := artifact_pointer(artifact, string_type)
	procedure, _ := retained_assign_test_proc(artifact, integer, integer, "")
	duplicate_proc, _ := retained_assign_test_proc(artifact, integer, integer, "odin")
	foreign_proc, _ := retained_assign_test_proc(artifact, integer, integer, "cdecl")
	different_result, _ := retained_assign_test_proc(artifact, integer, string_type, "")
	different_param, _ := retained_assign_test_proc(artifact, string_type, integer, "")
	named_proc, _ := artifact_distinct(artifact, procedure)
	other_named_proc, _ := artifact_distinct(artifact, duplicate_proc)
	slice, _ := artifact_slice(artifact, integer)
	ordinary_slice_proc, _ := retained_assign_test_proc(artifact, slice, integer, "")
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, params, results, false, "", slice, {})
	_ = retained_proc_add(artifact, params, results, true, "", integer, {})
	variadic_proc, _ := retained_proc_type(artifact, params, results, "", 0)
	members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, members, named, {})
	_ = retained_union_add(artifact, members, string_type, {})
	union_type, _ := retained_union_type(artifact, members)
	proc_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, proc_members, named_proc, {})
	_ = retained_union_add(artifact, proc_members, string_type, {})
	proc_union, _ := retained_union_type(artifact, proc_members)
	bits, _ := retained_range_bit_set(artifact, integer, 0, 0, 3, target.windows_amd64())
	same_bits, _ := retained_range_bit_set(artifact, integer, 0, 0, 3, target.windows_amd64())
	bit_fields := [?]Retained_Bit_Field{{name = "value", type = byte_type, bits = 1}}
	field_type, _ := retained_bit_field_type(artifact, byte_type, bit_fields[:], target.windows_amd64())
	same_bit_field, _ := retained_bit_field_type(artifact, byte_type, bit_fields[:], target.windows_amd64())
	record_fields, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "value", record_fields, .Variable, integer, false, {})
	record, _ := retained_struct_type(artifact, record_fields)
	soa, _ := retained_soa_type(artifact, record, 4, false, context.allocator)
	same_soa, _ := retained_soa_type(artifact, record, 4, false, context.allocator)
	soa_pointer, _ := retained_soa_pointer(artifact, soa)
	same_soa_pointer, _ := retained_soa_pointer(artifact, same_soa)
	for example in ([?]struct {source, destination: Type_ID, allowed: bool}{
		{named, alias, true}, {named, other_named, false}, {named, integer, false},
		{pointer, multi, true}, {multi, pointer, true},
		{named_pointer, named_multi, true}, {named_pointer, pointer, false},
		{pointer, other_pointer, false}, {pointer, raw, true},
		{named_proc, other_named_proc, true}, {procedure, foreign_proc, false},
		{procedure, different_result, false}, {procedure, different_param, false},
		{ordinary_slice_proc, variadic_proc, false}, {other_named_proc, proc_union, true},
		{bits, same_bits, true}, {field_type, same_bit_field, true},
		{soa, same_soa, true}, {soa_pointer, same_soa_pointer, true},
		{named, union_type, true}, {string_type, union_type, true}, {other_named, union_type, false},
		{floating, complex, true},
	}) {
		allowed, error := retained_type_assignable(artifact, example.source, example.destination)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, allowed, example.allowed)
	}
}

@(test)
retained_type_assignability_fails_closed_for_incomplete_or_subtype_rules :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	poly, _ := artifact_poly(artifact, "T")
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	incomplete, _ := artifact_reserve_named(artifact)
	enum_members, _ := artifact_scope(artifact, 0, .Block)
	incomplete_enum, _ := retained_enum_type(artifact, enum_members, integer, target.windows_amd64())
	fields, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "value", fields, .Variable, integer, false, {})
	record, _ := retained_struct_type(artifact, fields)
	record_pointer, _ := artifact_pointer(artifact, record)
	named_record_pointer, _ := artifact_distinct(artifact, record_pointer)
	integer_pointer, _ := artifact_pointer(artifact, integer)
	array, _ := artifact_array(artifact, integer, 3)
	variants, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, variants, integer, {})
	single_union, _ := retained_union_type(artifact, variants)
	for example in ([?]struct {source, destination: Type_ID}{
		{poly, poly}, {untyped, untyped}, {incomplete, incomplete},
		{incomplete_enum, incomplete_enum}, {record_pointer, integer_pointer},
		{named_record_pointer, record_pointer}, {record_pointer, single_union}, {integer, array},
	}) {
		_, error := retained_type_assignable(artifact, example.source, example.destination)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
	_, invalid := retained_type_assignable(artifact, 0, integer)
	testing.expect_value(t, invalid, Error.Invalid_Type)
}

// Reference: m3_type_deep_pointer_identity.
@(test)
retained_deep_pointer_identity_and_proof :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	incomplete, _ := artifact_reserve_named(artifact)
	left, right, different, other_kind, unresolved := integer, integer, boolean, integer, incomplete
	for i in 0..<4096 {
		if i % 2 == 0 {
			left, _ = artifact_pointer(artifact, left)
			right, _ = artifact_pointer(artifact, right)
			different, _ = artifact_pointer(artifact, different)
			if i == 2048 {
				other_kind, _ = artifact_multi_pointer(artifact, other_kind)
			} else {
				other_kind, _ = artifact_pointer(artifact, other_kind)
			}
			unresolved, _ = artifact_pointer(artifact, unresolved)
		} else {
			left, _ = artifact_multi_pointer(artifact, left)
			right, _ = artifact_multi_pointer(artifact, right)
			different, _ = artifact_multi_pointer(artifact, different)
			other_kind, _ = artifact_multi_pointer(artifact, other_kind)
			unresolved, _ = artifact_multi_pointer(artifact, unresolved)
		}
		if i == 2048 {right, _ = artifact_alias(artifact, right)}
	}
	right, _ = artifact_alias(artifact, right)
	for pair in ([?]struct {a, b: Type_ID, equal: bool}{
		{left, right, true}, {left, different, false}, {left, other_kind, false},
	}) {
		equal, equal_error := types_equal(artifact, pair.a, pair.b)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, pair.equal)
		assignable, assign_error := retained_type_assignable(artifact, pair.a, pair.b)
		testing.expect_value(t, assign_error, Error.None)
		testing.expect_value(t, assignable, pair.equal)
	}
	comparable, comparable_error := retained_type_comparable(artifact, left)
	testing.expect_value(t, comparable_error, Error.None)
	testing.expect(t, comparable)
	_, unresolved_error := retained_type_assignable(artifact, unresolved, unresolved)
	testing.expect_value(t, unresolved_error, Error.Uncovered_Construct)
	a, _ := retained_assign_test_proc(artifact, left, 0, "")
	b, _ := retained_assign_test_proc(artifact, right, 0, "")
	c, _ := retained_assign_test_proc(artifact, different, 0, "")
	params, _, shape_error := proc_shape_match(artifact, a, b)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, params)
	params, _, shape_error = proc_shape_match(artifact, a, c)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, !params)
	data := (^Artifact_Data)(artifact)
	data.types[int(left) - 1].elem_a = left
	_, corrupt_error := retained_type_assignable(artifact, left, right)
	testing.expect_value(t, corrupt_error, Error.Uncovered_Construct)
}

@(test)
retained_deep_pointer_proof_distinguishes_named_and_anonymous_cycles :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	named, _ := artifact_reserve_named(artifact)
	named_pointer, _ := artifact_pointer(artifact, named)
	named_fields, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "next", named_fields, .Variable, named_pointer, false, {})
	record, _ := retained_struct_type(artifact, named_fields)
	testing.expect_value(t, artifact_complete_named(artifact, named, record), Error.None)
	anonymous_fields, _ := artifact_scope(artifact, 0, .Block)
	anonymous, _ := retained_struct_type(artifact, anonymous_fields)
	anonymous_pointer, _ := artifact_pointer(artifact, anonymous)
	_, _ = artifact_symbol(artifact, "next", anonymous_fields, .Variable, anonymous_pointer, false, {})
	assignable, named_error := retained_type_assignable(artifact, named_pointer, named_pointer)
	testing.expect_value(t, named_error, Error.None)
	testing.expect(t, assignable)
	_, anonymous_error := retained_type_assignable(artifact, anonymous_pointer, anonymous_pointer)
	testing.expect_value(t, anonymous_error, Error.Uncovered_Construct)
	for _ in 0..<96 {
		named_pointer, _ = artifact_pointer(artifact, named_pointer)
		anonymous_pointer, _ = artifact_pointer(artifact, anonymous_pointer)
	}
	assignable, named_error = retained_type_assignable(artifact, named_pointer, named_pointer)
	testing.expect_value(t, named_error, Error.None)
	testing.expect(t, assignable)
	_, anonymous_error = retained_type_assignable(artifact, anonymous_pointer, anonymous_pointer)
	testing.expect_value(t, anonymous_error, Error.Uncovered_Construct)
}

// Reference: m3_type_deep_container_identity.
@(test)
retained_deep_container_identity_and_proof :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	incomplete, _ := artifact_reserve_named(artifact)
	left, right, different, unresolved := integer, integer, boolean, incomplete
	for i in 0..<4096 {
		switch i % 3 {
		case 0:
			left, _ = artifact_slice(artifact, left)
			right, _ = artifact_slice(artifact, right)
			different, _ = artifact_slice(artifact, different)
			unresolved, _ = artifact_slice(artifact, unresolved)
		case 1:
			left, _ = retained_dynamic_array(artifact, left)
			right, _ = retained_dynamic_array(artifact, right)
			different, _ = retained_dynamic_array(artifact, different)
			unresolved, _ = retained_dynamic_array(artifact, unresolved)
		case 2:
			left, _ = artifact_pointer(artifact, left)
			right, _ = artifact_pointer(artifact, right)
			different, _ = artifact_pointer(artifact, different)
			unresolved, _ = artifact_pointer(artifact, unresolved)
		}
	}
	equal, equal_error := types_equal(artifact, left, right)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	equal, equal_error = types_equal(artifact, left, different)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	assignable, assign_error := retained_type_assignable(artifact, left, right)
	testing.expect_value(t, assign_error, Error.None)
	testing.expect(t, assignable)
	comparable, comparable_error := retained_type_comparable(artifact, left)
	testing.expect_value(t, comparable_error, Error.None)
	testing.expect(t, !comparable)
	_, unresolved_error := retained_type_assignable(artifact, unresolved, unresolved)
	testing.expect_value(t, unresolved_error, Error.Uncovered_Construct)
	a, _ := retained_assign_test_proc(artifact, left, 0, "")
	b, _ := retained_assign_test_proc(artifact, right, 0, "")
	c, _ := retained_assign_test_proc(artifact, different, 0, "")
	params, _, shape_error := proc_shape_match(artifact, a, b)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, params)
	params, _, shape_error = proc_shape_match(artifact, a, c)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, !params)
	row_matrix, _ := retained_matrix_type(artifact, integer, 2, 3, true)
	column_matrix, _ := retained_matrix_type(artifact, integer, 2, 3, false)
	row_array, _ := artifact_array(artifact, row_matrix, 1)
	column_array, _ := artifact_array(artifact, column_matrix, 1)
	equal, equal_error = types_equal(artifact, row_array, column_array)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	fixed_three, _ := retained_fixed_dynamic_array(artifact, integer, 3)
	fixed_four, _ := retained_fixed_dynamic_array(artifact, integer, 4)
	slice_three, _ := artifact_slice(artifact, fixed_three)
	slice_four, _ := artifact_slice(artifact, fixed_four)
	equal, equal_error = types_equal(artifact, slice_three, slice_four)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	named, _ := artifact_reserve_named(artifact)
	recursive_slice, _ := artifact_slice(artifact, named)
	testing.expect_value(t, artifact_complete_named(artifact, named, recursive_slice), Error.None)
	assignable, assign_error = retained_type_assignable(artifact, recursive_slice, recursive_slice)
	testing.expect_value(t, assign_error, Error.None)
	testing.expect(t, assignable)
	fields, _ := artifact_scope(artifact, 0, .Block)
	record, _ := retained_struct_type(artifact, fields)
	anonymous_slice, _ := artifact_slice(artifact, record)
	_, _ = artifact_symbol(artifact, "next", fields, .Variable, anonymous_slice, false, {})
	_, anonymous_error := retained_type_assignable(artifact, anonymous_slice, anonymous_slice)
	testing.expect_value(t, anonymous_error, Error.Uncovered_Construct)
}

// Reference: m3_type_deep_array_identity.
@(test)
retained_deep_array_identity_and_comparability :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	left, right, different := integer, integer, integer
	for i in 0..<4096 {
		left, _ = artifact_array(artifact, left, 1)
		right, _ = artifact_array(artifact, right, 1)
		different, _ = artifact_array(artifact, different, 2 if i == 2048 else 1)
	}

	equal, equal_error := types_equal(artifact, left, right)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	equal, equal_error = types_equal(artifact, left, different)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	assignable, assign_error := retained_type_assignable(artifact, left, right)
	testing.expect_value(t, assign_error, Error.None)
	testing.expect(t, assignable)
	comparable, comparable_error := retained_type_comparable(artifact, left)
	testing.expect_value(t, comparable_error, Error.None)
	testing.expect(t, comparable)
	a, _ := retained_assign_test_proc(artifact, left, 0, "")
	b, _ := retained_assign_test_proc(artifact, right, 0, "")
	c, _ := retained_assign_test_proc(artifact, different, 0, "")
	params, _, shape_error := proc_shape_match(artifact, a, b)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, params)
	params, _, shape_error = proc_shape_match(artifact, a, c)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, !params)
	named, _ := artifact_reserve_named(artifact)
	cyclic_array, _ := artifact_array(artifact, named, 1)
	testing.expect_value(t, artifact_complete_named(artifact, named, cyclic_array), Error.None)
	_, cyclic_error := retained_type_comparable(artifact, cyclic_array)
	testing.expect_value(t, cyclic_error, Error.Uncovered_Construct)
}

// Reference: m3_type_deep_map_identity.
@(test)
retained_deep_map_identity_and_comparability :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	left, right, different, different_key := integer, integer, boolean, integer
	for i in 0..<1024 {
		left, _ = artifact_map(artifact, integer, left)
		right, _ = artifact_map(artifact, integer, right)
		different, _ = artifact_map(artifact, integer, different)
		key := boolean if i == 64 else integer
		different_key, _ = artifact_map(artifact, key, different_key)
		if i == 64 {
			right, _ = artifact_alias(artifact, right)
			left, _ = artifact_array(artifact, left, 1)
			right, _ = artifact_array(artifact, right, 1)
			different, _ = artifact_array(artifact, different, 1)
			different_key, _ = artifact_array(artifact, different_key, 1)
		}
	}
	for example in ([?]struct {other: Type_ID, equal: bool}{
		{right, true}, {different, false}, {different_key, false},
	}) {
		equal, equal_error := types_equal(artifact, left, example.other)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	assignable, assign_error := retained_type_assignable(artifact, left, right)
	testing.expect_value(t, assign_error, Error.None)
	testing.expect(t, assignable)
	comparable, comparable_error := retained_type_comparable(artifact, left)
	testing.expect_value(t, comparable_error, Error.None)
	testing.expect(t, !comparable)
	left_proc, _ := retained_assign_test_proc(artifact, left, 0, "")
	right_proc, _ := retained_assign_test_proc(artifact, right, 0, "")
	different_proc, _ := retained_assign_test_proc(artifact, different_key, 0, "")
	params, _, shape_error := proc_shape_match(artifact, left_proc, right_proc)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, params)
	params, _, shape_error = proc_shape_match(artifact, left_proc, different_proc)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, !params)
	corrupt, _ := artifact_map(artifact, integer, integer)
	(^Artifact_Data)(artifact).types[int(corrupt) - 1].elem_a = corrupt
	_, corrupt_error := retained_type_assignable(artifact, corrupt, corrupt)
	testing.expect_value(t, corrupt_error, Error.Uncovered_Construct)
}
