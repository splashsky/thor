package semantic

import "../target"
import "core:testing"

@(private="package", require_results)
retained_compare_test_struct :: proc(artifact: Artifact, field: Type_ID, raw, simple: bool) -> (Type_ID, Error) {
	members, error := artifact_scope(artifact, 0, .Block)
	if error != .None {return 0, error}
	_, symbol_error := artifact_symbol(artifact, "value", members, .Variable, field, false, {})
	if symbol_error != .None {return 0, symbol_error}
	return retained_struct_type(artifact, members, raw_union = raw, simple = simple)
}

// Reference: m3_type_comparable and m3_type_comparable_raw_float.
@(test)
retained_type_comparability_records_and_raw_unions :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	floating, _ := retained_typed_basic(artifact, .F32)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	string_type, _ := retained_typed_basic(artifact, .String)
	any, _ := retained_typed_basic(artifact, .Any)
	pointer, _ := artifact_pointer(artifact, integer)
	slice, _ := artifact_slice(artifact, integer)
	floats, _ := artifact_array(artifact, floating, 3)
	flags, _ := retained_range_bit_set(artifact, integer, 0, 0, 3, target.windows_amd64())
	fields_bits := [?]Retained_Bit_Field{{name = "value", type = byte_type, bits = 1}}
	field_type, _ := retained_bit_field_type(artifact, byte_type, fields_bits[:], target.windows_amd64())
	plain, _ := retained_compare_test_struct(artifact, floating, false, false)
	record_int, _ := retained_compare_test_struct(artifact, integer, false, false)
	soa, _ := retained_soa_type(artifact, record_int, 4, false, context.allocator)
	soa_pointer, _ := retained_soa_pointer(artifact, soa)
	raw_soa, _ := retained_compare_test_struct(artifact, soa, true, false)
	raw_int, _ := retained_compare_test_struct(artifact, integer, true, false)
	raw_float, _ := retained_compare_test_struct(artifact, floating, true, false)
	raw_simple, _ := retained_compare_test_struct(artifact, floating, true, true)
	raw_string, _ := retained_compare_test_struct(artifact, string_type, true, false)
	struct_slice, _ := retained_compare_test_struct(artifact, slice, false, false)
	fields, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, fields, integer, {})
	_ = retained_union_add(artifact, fields, slice, {})
	mixed_union, _ := retained_union_type(artifact, fields)
	single_int, _ := artifact_tuple(artifact, []Tuple_Element{{integer, ""}})
	single_float, _ := artifact_tuple(artifact, []Tuple_Element{{floating, ""}})
	double_int, _ := artifact_tuple(artifact, []Tuple_Element{{integer, ""}, {integer, ""}})
	empty, _ := artifact_tuple(artifact, nil)
	raw_single_int, _ := retained_compare_test_struct(artifact, single_int, true, false)
	raw_single_float, _ := retained_compare_test_struct(artifact, single_float, true, false)
	raw_double_int, _ := retained_compare_test_struct(artifact, double_int, true, false)
	raw_empty, _ := retained_compare_test_struct(artifact, empty, true, false)
	for example in ([?]struct {type: Type_ID, comparable: bool}{
		{integer, true}, {floating, true}, {string_type, true}, {any, false},
		{pointer, true}, {slice, false}, {floats, true}, {plain, true},
		{flags, true}, {field_type, true},
		{soa, false}, {soa_pointer, true}, {raw_soa, true},
		{raw_int, true}, {raw_float, false}, {raw_simple, true}, {raw_string, false},
		{struct_slice, false}, {mixed_union, false},
		{single_int, false}, {raw_single_int, true}, {raw_single_float, false},
		{raw_double_int, false}, {raw_empty, false},
	}) {
		comparable, error := retained_type_comparable(artifact, example.type)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, comparable, example.comparable)
	}
}

@(test)
retained_type_comparability_fails_closed_for_incomplete_types :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	unresolved, _ := artifact_reserve_named(artifact)
	pointer, _ := artifact_pointer(artifact, unresolved)
	poly, _ := artifact_poly(artifact, "T")
	for type in ([?]Type_ID{unresolved, pointer, poly}) {
		_, error := retained_type_comparable(artifact, type)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
	_, invalid := retained_type_comparable(artifact, 0)
	testing.expect_value(t, invalid, Error.Invalid_Type)
}
