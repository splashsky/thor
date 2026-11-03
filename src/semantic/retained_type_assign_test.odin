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
