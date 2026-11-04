package semantic

import "core:testing"

// Reference: m3builtin_soa_unzip.
@(test)
retained_builtin_soa_unzip_returns_ordered_slices :: proc(t: ^testing.T) {
	for example in 0..<3 {
		slice := example != 1
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		floating, _ := retained_typed_basic(f.artifact, .F64)
		members, _ := artifact_scope(f.artifact, 0, .Block)
		_, _ = artifact_symbol(f.artifact, "x", members, .Variable, integer, false, {})
		_, _ = artifact_symbol(f.artifact, "y", members, .Variable, floating, false, {})
		record, _ := retained_struct_type(f.artifact, members)
		if example == 2 {
			record, _ = artifact_array(f.artifact, integer, 2)
			floating = integer
		}
		soa, soa_error := retained_soa_type(f.artifact, record, 0 if slice else 3, slice, context.allocator)
		if !testing.expect_value(t, soa_error, Error.None) {retained_builtin_test_destroy(&f); return}
		named, _ := artifact_distinct(f.artifact, soa)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = named})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.SOA_Unzip), &report)
		if !slice {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			count, count_error := tuple_count(f.artifact, result.type)
			if testing.expect_value(t, count_error, Error.None) && testing.expect_value(t, count, 2) {
				for type, index in ([2]Type_ID{integer, floating}) {
					got, got_error := tuple_element(f.artifact, result.type, index)
					expected, expected_error := artifact_slice(f.artifact, type)
					testing.expect_value(t, got_error, Error.None)
					testing.expect_value(t, expected_error, Error.None)
					same, same_error := types_equal(f.artifact, got, expected)
					testing.expect_value(t, same_error, Error.None)
					testing.expect(t, same)
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
