package semantic

import "core:testing"

// Reference: m3_nested_soa_unzip.
@(test)
retained_builtin_soa_unzip_projects_nested_metadata :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
	allocator_members, _ := artifact_scope(f.artifact, 0, .Block)
	_, _ = artifact_symbol(f.artifact, "procedure", allocator_members, .Variable, rawptr, false, {})
	_, _ = artifact_symbol(f.artifact, "data", allocator_members, .Variable, rawptr, false, {})
	allocator_type, _ := retained_struct_type(f.artifact, allocator_members)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	_, _ = artifact_symbol(f.artifact, "x", members, .Variable, integer, false, {})
	record, _ := retained_struct_type(f.artifact, members)
	inner, inner_error := retained_soa_type(f.artifact, record, 0, false, context.allocator, true, allocator_type)
	if !testing.expect_value(t, inner_error, Error.None) {return}
	outer, outer_error := retained_soa_type(f.artifact, inner, 0, true, context.allocator)
	if !testing.expect_value(t, outer_error, Error.None) {return}
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = outer})
	report: Uncovered_Report
	result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.SOA_Unzip), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	count, count_error := tuple_count(f.artifact, result.type)
	testing.expect_value(t, count_error, Error.None)
	if !testing.expect_value(t, count, 4) {return}
	pointer, _ := artifact_multi_pointer(f.artifact, integer)
	for type, index in ([4]Type_ID{pointer, integer, integer, allocator_type}) {
		element, element_error := tuple_element(f.artifact, result.type, index)
		expected, expected_error := artifact_slice(f.artifact, type)
		testing.expect_value(t, element_error, Error.None)
		testing.expect_value(t, expected_error, Error.None)
		equal, equal_error := types_equal(f.artifact, element, expected)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
}
