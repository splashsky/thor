package semantic

import "core:testing"

@(private="package", require_results)
retained_unique_test_proc :: proc(artifact: Artifact, parameter, result: Type_ID, parameter_name, result_name: string) -> (Type_ID, Error) {
	params, error := artifact_scope(artifact, 0, .Block)
	if error != .None {return 0, error}
	results, results_error := artifact_scope(artifact, 0, .Block)
	if results_error != .None {return 0, results_error}
	if parameter != 0 {
		if add_error := retained_proc_add(artifact, params, results, false, parameter_name, parameter, {}); add_error != .None {
			return 0, add_error
		}
	}
	if result != 0 {
		if add_error := retained_proc_add(artifact, params, results, true, result_name, result, {}); add_error != .None {
			return 0, add_error
		}
	}
	return retained_proc_type(artifact, params, results, "")
}

@(test)
retained_unique_tuple_names_and_composite_types :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	first, _ := retained_unique_test_proc(artifact, integer, integer, "first", "answer")
	same, _ := retained_unique_test_proc(artifact, integer, integer, "first", "answer")
	other_parameter, _ := retained_unique_test_proc(artifact, integer, integer, "second", "answer")
	other_result, _ := retained_unique_test_proc(artifact, integer, integer, "first", "other")
	blank, _ := retained_unique_test_proc(artifact, integer, integer, "_", "")
	unnamed, _ := retained_unique_test_proc(artifact, integer, integer, "", "")
	alias, _ := artifact_alias(artifact, first)
	left_tuple, _ := artifact_tuple(artifact, []Tuple_Element{{first, "result"}})
	same_tuple, _ := artifact_tuple(artifact, []Tuple_Element{{same, "result"}})
	other_tuple, _ := artifact_tuple(artifact, []Tuple_Element{{same, "other"}})
	nested_tuple, _ := artifact_tuple(artifact, []Tuple_Element{{other_result, "result"}})
	left_pointer, _ := artifact_pointer(artifact, first)
	right_pointer, _ := artifact_pointer(artifact, other_parameter)
	left_slice, _ := artifact_slice(artifact, first)
	right_slice, _ := artifact_slice(artifact, other_parameter)
	left_map, _ := artifact_map(artifact, integer, first)
	right_map, _ := artifact_map(artifact, integer, other_parameter)
	left_key, _ := artifact_map(artifact, first, integer)
	right_key, _ := artifact_map(artifact, other_parameter, integer)
	left_fields, _ := artifact_scope(artifact, 0, .Block)
	right_fields, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "cb", left_fields, .Variable, first, false, {})
	_, _ = artifact_symbol(artifact, "cb", right_fields, .Variable, other_parameter, false, {})
	left_record, _ := retained_struct_type(artifact, left_fields)
	right_record, _ := retained_struct_type(artifact, right_fields)
	left_variants, _ := artifact_scope(artifact, 0, .Block)
	right_variants, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, left_variants, first, {})
	_ = retained_union_add(artifact, right_variants, other_parameter, {})
	left_union, _ := retained_union_type(artifact, left_variants)
	right_union, _ := retained_union_type(artifact, right_variants)
	for example in ([?]struct {left, right: Type_ID, equal: bool}{
		{first, same, true}, {first, alias, true}, {blank, unnamed, true},
		{first, other_parameter, false}, {first, other_result, false},
		{left_tuple, same_tuple, true}, {left_tuple, other_tuple, false},
		{left_tuple, nested_tuple, false}, {left_pointer, right_pointer, false},
		{left_slice, right_slice, false}, {left_map, right_map, false},
		{left_key, right_key, false}, {left_record, right_record, false},
		{left_union, right_union, false},
	}) {
		equal, error := retained_type_unique_tuples_equal(artifact, example.left, example.right)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	ordinary, ordinary_error := types_equal(artifact, left_record, right_record)
	testing.expect_value(t, ordinary_error, Error.None)
	testing.expect(t, ordinary)
}

@(test)
retained_unique_tuple_identity_handles_recursion_and_unproven_types :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	named, _ := artifact_reserve_named(artifact)
	pointer, _ := artifact_pointer(artifact, named)
	fields, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "next", fields, .Variable, pointer, false, {})
	record, _ := retained_struct_type(artifact, fields)
	testing.expect_value(t, artifact_complete_named(artifact, named, record), Error.None)
	alias, _ := artifact_alias(artifact, named)
	other_named, _ := artifact_distinct(artifact, record)
	equal, error := retained_type_unique_tuples_equal(artifact, named, alias)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, equal)
	equal, error = retained_type_unique_tuples_equal(artifact, named, other_named)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !equal)

	left, _ := retained_unique_test_proc(artifact, integer, integer, "left", "")
	right, _ := retained_unique_test_proc(artifact, integer, integer, "right", "")
	for _ in 0..<512 {
		left, _ = artifact_array(artifact, left, 1)
		right, _ = artifact_array(artifact, right, 1)
	}
	equal, error = retained_type_unique_tuples_equal(artifact, left, right)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !equal)

	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "constant", params, .Constant, integer, false, {})
	legacy, _ := artifact_proc(artifact, params, results, "")
	incomplete, _ := artifact_reserve_named(artifact)
	for type in ([?]Type_ID{legacy, incomplete}) {
		_, error = retained_type_unique_tuples_equal(artifact, type, type)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
	_, error = retained_type_unique_tuples_equal(artifact, 0, integer)
	testing.expect_value(t, error, Error.Invalid_Type)
}
