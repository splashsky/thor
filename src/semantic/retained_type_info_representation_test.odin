package semantic

import "../target"
import "core:testing"

// Reference: m3_type_info_variant_kinds.
@(test)
retained_type_info_variants_and_explicit_layout :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	float, _ := retained_typed_basic(artifact, .F32)
	alias, _ := artifact_alias(artifact, integer)
	named, _ := artifact_distinct(artifact, integer)
	pointer, _ := artifact_pointer(artifact, integer)
	multi, _ := artifact_multi_pointer(artifact, integer)
	array, _ := artifact_array(artifact, byte_type, 4)
	dynamic_array, _ := retained_dynamic_array(artifact, byte_type)
	fixed, _ := retained_fixed_dynamic_array(artifact, byte_type, 4)
	slice, _ := artifact_slice(artifact, byte_type)
	map_type, _ := artifact_map(artifact, integer, integer)
	procedure, _ := retained_test_proc(artifact, integer, 0, "", 1)
	fields, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", fields, .Variable, integer, false, {})
	record, _ := retained_struct_type(artifact, fields)
	soa, _ := retained_soa_type(artifact, record, 4, false, context.allocator)
	soa_pointer, _ := retained_soa_pointer(artifact, soa)
	variants, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, variants, integer, {})
	string_type, _ := retained_typed_basic(artifact, .String)
	_ = retained_union_add(artifact, variants, string_type, {})
	union_type, _ := retained_union_type(artifact, variants)
	enum_scope, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, enum_scope, byte_type, description)
	_, _ = retained_enum_add(artifact, enum_type, 0, "A", exact_test_int("0"), false, {}, description, context.allocator)
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	bits, _ := retained_range_bit_set(artifact, integer, 0, 0, 7, description)
	vector, _ := retained_simd_type(artifact, float, 4)
	matrix_type, _ := retained_matrix_type(artifact, float, 2, 2, false)
	bit_fields := [?]Retained_Bit_Field{{name = "a", type = byte_type, bits = 1}}
	bit_field_type, _ := retained_bit_field_type(artifact, byte_type, bit_fields[:], description)
	tuple, _ := artifact_tuple(artifact, []Tuple_Element{{integer, "a"}, {byte_type, "b"}})
	for example in ([?]struct {type: Type_ID, variant: Retained_Runtime_Entity, size, align: u64}{
		{integer, .Type_Info_Integer, 8, 8}, {alias, .Type_Info_Integer, 8, 8},
		{named, .Type_Info_Named, 8, 8}, {pointer, .Type_Info_Pointer, 8, 8},
		{multi, .Type_Info_Multi_Pointer, 8, 8}, {array, .Type_Info_Array, 4, 1},
		{dynamic_array, .Type_Info_Dynamic_Array, 40, 8}, {fixed, .Type_Info_Fixed_Capacity_Dynamic_Array, 16, 8},
		{slice, .Type_Info_Slice, 16, 8}, {map_type, .Type_Info_Map, 32, 8},
		{procedure, .Type_Info_Procedure, 8, 8}, {record, .Type_Info_Struct, 8, 8},
		{soa, .Type_Info_Struct, 32, 8}, {soa_pointer, .Type_Info_Soa_Pointer, 16, 8},
		{union_type, .Type_Info_Union, 24, 8}, {enum_type, .Type_Info_Enum, 1, 1},
		{bits, .Type_Info_Bit_Set, 1, 1}, {vector, .Type_Info_Simd_Vector, 16, 16},
		{matrix_type, .Type_Info_Matrix, 16, 4}, {bit_field_type, .Type_Info_Bit_Field, 1, 1},
		{tuple, .Type_Info_Parameters, 16, 8},
	}) {
		result, error := retained_type_info_representation(artifact, example.type, description)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.variant, example.variant)
		testing.expect_value(t, result.size, example.size)
		testing.expect_value(t, result.align, example.align)
	}
	for example in ([?]struct {basic: target.Basic_Kind, variant: Retained_Runtime_Entity, size, align: u64}{
		{.Bool, .Type_Info_Boolean, 1, 1}, {.Rune, .Type_Info_Rune, 4, 4},
		{.F32, .Type_Info_Float, 4, 4}, {.Complex64, .Type_Info_Complex, 8, 4},
		{.Quaternion128, .Type_Info_Quaternion, 16, 4}, {.CString16, .Type_Info_String, 8, 8},
		{.Any, .Type_Info_Any, 16, 8}, {.Typeid, .Type_Info_Type_Id, 8, 8},
		{.Rawptr, .Type_Info_Pointer, 8, 8}, {.I16be, .Type_Info_Integer, 2, 2},
	}) {
		basic, _ := retained_typed_basic(artifact, example.basic)
		result, error := retained_type_info_representation(artifact, basic, description)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.variant, example.variant)
		testing.expect_value(t, result.size, example.size)
		testing.expect_value(t, result.align, example.align)
	}
}

@(test)
retained_type_info_rejects_unproven_types_and_targets :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	incomplete, _ := artifact_reserve_named(artifact)
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	for type in ([?]Type_ID{incomplete, untyped}) {
		_, error := retained_type_info_representation(artifact, type, target.windows_amd64())
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
	_, error := retained_type_info_representation(artifact, 0, target.windows_amd64())
	testing.expect_value(t, error, Error.Invalid_Type)
	description := target.windows_amd64()
	description.layout.pointer_size = 4
	_, error = retained_type_info_representation(artifact, integer, description)
	testing.expect_value(t, error, Error.Invalid_Kind)
}

@(test)
retained_type_info_rejects_invalid_legacy_matrices :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	named, _ := artifact_distinct(artifact, integer)
	valid, _ := artifact_matrix(artifact, named, 8, 8)
	_, valid_error := retained_type_info_representation(artifact, valid, target.windows_amd64())
	testing.expect_value(t, valid_error, Error.None)
	zero, _ := artifact_matrix(artifact, integer, 0, 2)
	too_large, _ := artifact_matrix(artifact, integer, 9, 8)
	bad_element, _ := artifact_matrix(artifact, boolean, 2, 2)
	nested, _ := artifact_pointer(artifact, bad_element)
	for type in ([?]Type_ID{zero, too_large, bad_element, nested}) {
		_, error := retained_type_info_representation(artifact, type, target.windows_amd64())
		testing.expect_value(t, error, Error.Uncovered_Construct)
		_, equal_error := retained_type_unique_tuples_equal(artifact, type, type)
		testing.expect_value(t, equal_error, Error.Uncovered_Construct)
	}
}
