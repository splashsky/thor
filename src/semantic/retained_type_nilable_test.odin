package semantic

import "../target"
import "core:testing"

@(test)
retained_nilability_types :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	pointer, _ := artifact_pointer(artifact, integer)
	multi, _ := artifact_multi_pointer(artifact, integer)
	slice, _ := artifact_slice(artifact, integer)
	dynamic_array, _ := retained_dynamic_array(artifact, integer)
	fixed_dynamic, _ := retained_fixed_dynamic_array(artifact, integer, 2)
	array, _ := artifact_array(artifact, integer, 2)
	map_type, _ := artifact_map(artifact, integer, integer)
	matrix_type, _ := retained_matrix_type(artifact, integer, 2, 2, false)
	vector, _ := retained_simd_type(artifact, integer, 4)
	fields, _ := artifact_scope(artifact, 0, .Block)
	record, _ := retained_struct_type(artifact, fields)
	soa_fixed, _ := retained_soa_type(artifact, record, 2, false, context.allocator)
	soa_slice, _ := retained_soa_type(artifact, record, 0, true, context.allocator)
	soa_dynamic, _ := retained_soa_type(artifact, record, 0, false, context.allocator, true, integer)
	soa_pointer, _ := retained_soa_pointer(artifact, soa_slice)
	tagged, _ := retained_test_union(artifact, []Type_ID{pointer, multi})
	no_nil, _ := retained_test_union(artifact, []Type_ID{pointer, multi}, .No_Nil)
	shared, _ := retained_test_union(artifact, []Type_ID{pointer, multi}, .Shared_Nil)
	named, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, named, tagged), Error.None)
	alias, _ := artifact_alias(artifact, named)
	distinct_struct, _ := artifact_distinct(artifact, record)
	enum_scope, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, enum_scope, integer, target.windows_amd64())
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	enum_array, _ := retained_enumerated_array(artifact, integer, enum_type, context.allocator)
	set_type, _ := retained_range_bit_set(artifact, integer, 0, 0, 3, target.windows_amd64())
	fields_bits := [?]Retained_Bit_Field{{"x", integer, 1, {}}}
	bit_field_type, _ := retained_bit_field_type(artifact, integer, fields_bits[:], target.windows_amd64())
	tuple, _ := artifact_tuple(artifact, []Tuple_Element{{integer, ""}, {pointer, ""}})
	legacy_scope, _ := artifact_scope(artifact, 0, .Block)
	legacy_struct, _ := artifact_struct(artifact, legacy_scope)
	untyped_nil, _ := retained_untyped_basic(artifact, .Nil)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	procedure, _ := retained_proc_type(artifact, params, results, "contextless")
	for basic in ([?]target.Basic_Kind{.Rawptr, .Any, .CString, .CString16, .Typeid}) {
		id, _ := retained_typed_basic(artifact, basic)
		nilable, nil_error := retained_nilable(artifact, id)
		testing.expect_value(t, nil_error, Error.None)
		testing.expect(t, nilable)
	}
	for example in ([?]struct {id: Type_ID, nilable: bool}{
		{pointer, true}, {multi, true}, {slice, true}, {dynamic_array, true},
		{map_type, true}, {procedure, true}, {enum_type, true}, {set_type, true},
		{tagged, true}, {no_nil, false}, {shared, true}, {named, true}, {alias, true},
		{record, false}, {legacy_struct, false}, {distinct_struct, false}, {integer, false},
		{array, false}, {enum_array, false}, {fixed_dynamic, false}, {matrix_type, false},
		{vector, false}, {bit_field_type, false}, {tuple, false}, {untyped_nil, false},
		{soa_fixed, false}, {soa_slice, true}, {soa_dynamic, true}, {soa_pointer, true},
	}) {
		nilable, nil_error := retained_nilable(artifact, example.id)
		testing.expect_value(t, nil_error, Error.None)
		testing.expect_value(t, nilable, example.nilable)
	}
	unresolved, _ := artifact_reserve_named(artifact)
	_, unresolved_error := retained_nilable(artifact, unresolved)
	testing.expect_value(t, unresolved_error, Error.Invalid_Type)
	_, invalid_error := retained_nilable(artifact, 0)
	testing.expect_value(t, invalid_error, Error.Invalid_Type)
	poly, _ := artifact_poly(artifact, "T")
	_, poly_error := retained_nilable(artifact, poly)
	testing.expect_value(t, poly_error, Error.Invalid_Kind)
	_, dynamic_shared_error := retained_test_union(artifact, []Type_ID{dynamic_array}, .Shared_Nil)
	testing.expect_value(t, dynamic_shared_error, Error.None)
	_, struct_shared_error := retained_test_union(artifact, []Type_ID{record}, .Shared_Nil)
	testing.expect_value(t, struct_shared_error, Error.Invalid_Value)
	_, vector_shared_error := retained_test_union(artifact, []Type_ID{vector}, .Shared_Nil)
	testing.expect_value(t, vector_shared_error, Error.Invalid_Value)
	invalid_members, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_union_add(artifact, invalid_members, untyped_nil, {}), Error.None)
	_, invalid_variant_error := retained_union_type(artifact, invalid_members, .Shared_Nil, allow_invalid_nil = true)
	testing.expect_value(t, invalid_variant_error, Error.Invalid_Kind)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{checker = checker, scratch = context.allocator}
	nil_value := Retained_Operand{mode = .Constant, type = untyped_nil}
	for example in ([?]struct {id: Type_ID, assignable: bool}{
		{dynamic_array, true}, {tagged, true}, {alias, true}, {no_nil, false}, {record, false},
	}) {
		assignable, assignment_error := retained_is_assignable_to(input, nil_value, example.id, false)
		testing.expect_value(t, assignment_error, Error.None)
		testing.expect_value(t, assignable, example.assignable)
	}
}
