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

			// Reference: m3builtin_soa_zip.
			@(test)
			retained_builtin_soa_zip_checks_named_slices :: proc(t: ^testing.T) {
				for example in 0..<5 {
					f: Retained_Builtin_Test
					if !retained_builtin_quaternion_test_make(t, &f, example == 2) {retained_builtin_test_destroy(&f); return}
					data := (^Retained_Checker_Data)(f.checker)
					integer, _ := retained_typed_basic(f.artifact, .I32)
					floating, _ := retained_typed_basic(f.artifact, .F64)
					members, _ := artifact_scope(f.artifact, 0, .Block)
					names := [4]string{"a", "b", "c", "d"}
					for field, i in ([4]string{"z", "w", "y", "x"}) {
						type := integer if i % 2 == 0 else floating
						_, _ = artifact_symbol(f.artifact, field, members, .Variable, type, false, {})
						slice, _ := artifact_slice(f.artifact, type)
						_, _ = retained_universe_add(data, names[i], .Variable, {mode = .Variable, type = slice})
					}
					record, _ := retained_struct_type(f.artifact, members)
					expected, _ := retained_soa_type(f.artifact, record, 0, true, context.allocator)
					input := retained_builtin_test_input(&f)
					if example == 1 {
						hint_members, _ := artifact_scope(f.artifact, 0, .Block)
						for field, i in ([4]string{"x", "y", "w", "z"}) {
							type := floating if i % 2 == 0 else integer
							_, _ = artifact_symbol(f.artifact, field, hint_members, .Variable, type, false, {})
						}
						hint_record, _ := retained_struct_type(f.artifact, hint_members)
						named, _ := artifact_distinct(f.artifact, hint_record)
						expected, _ = retained_soa_type(f.artifact, named, 0, true, context.allocator)
						input.expected_type = expected
					} else if example == 3 {
						other_members, _ := artifact_scope(f.artifact, 0, .Block)
						_, _ = artifact_symbol(f.artifact, "other", other_members, .Variable, integer, false, {})
						other, _ := retained_struct_type(f.artifact, other_members)
						input.expected_type, _ = retained_soa_type(f.artifact, other, 0, true, context.allocator)
					} else if example == 4 {
						other_members, _ := artifact_scope(f.artifact, 0, .Block)
						for field, i in ([4]string{"z", "w", "y", "x"}) {
							type := integer if i % 2 == 0 else floating
							_, _ = artifact_symbol(f.artifact, field, other_members, .Variable, type, false, {})
						}
						_, _ = artifact_symbol(f.artifact, "other", other_members, .Variable, integer, false, {})
						other, _ := retained_struct_type(f.artifact, other_members)
						input.expected_type, _ = retained_soa_type(f.artifact, other, 0, true, context.allocator)
					}
					entries: [1]Builtin_Uncovered
					report := Uncovered_Report{builtins = entries[:]}
					result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.SOA_Zip), &report)
					if example == 2 {
						testing.expect_value(t, error, Error.Uncovered_Construct)
					} else if testing.expect_value(t, error, Error.None) {
						testing.expect_value(t, result.mode, Addressing_Mode.Value)
						same, same_error := types_equal(f.artifact, result.type, expected)
						testing.expect_value(t, same_error, Error.None)
						testing.expect(t, same)
					}
					retained_builtin_test_destroy(&f)
				}
			}

			// Reference: m3builtin_soa_zip_positional.
			@(test)
			retained_builtin_soa_zip_checks_positional_slices :: proc(t: ^testing.T) {
				for example in 0..<3 {
					f: Retained_Builtin_Test
					if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
					data := (^Retained_Checker_Data)(f.checker)
					integer, _ := retained_typed_basic(f.artifact, .I32)
					floating, _ := retained_typed_basic(f.artifact, .F64)
					for name, i in ([2]string{"x", "y"}) {
						type := integer if i == 0 else floating
						slice, _ := artifact_slice(f.artifact, type)
						_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = slice})
					}
					members, _ := artifact_scope(f.artifact, 0, .Block)
					first, second := "_0", "_1"
					if example == 1 {first, second = "x", "y"}
					_, _ = artifact_symbol(f.artifact, first, members, .Variable, integer, false, {})
					_, _ = artifact_symbol(f.artifact, second, members, .Variable, floating, false, {})
					record, _ := retained_struct_type(f.artifact, members)
					if example == 1 {record, _ = artifact_distinct(f.artifact, record)}
					expected, _ := retained_soa_type(f.artifact, record, 0, true, context.allocator)
					input := retained_builtin_test_input(&f)
					if example == 1 {
						input.expected_type = expected
					} else if example == 2 {
						mismatched, _ := artifact_scope(f.artifact, 0, .Block)
						_, _ = artifact_symbol(f.artifact, "x", mismatched, .Variable, floating, false, {})
						_, _ = artifact_symbol(f.artifact, "y", mismatched, .Variable, integer, false, {})
						other, _ := retained_struct_type(f.artifact, mismatched)
						input.expected_type, _ = retained_soa_type(f.artifact, other, 0, true, context.allocator)
					}
					entries: [1]Builtin_Uncovered
					report := Uncovered_Report{builtins = entries[:]}
					result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.SOA_Zip), &report)
					if testing.expect_value(t, error, Error.None) {
						testing.expect_value(t, result.mode, Addressing_Mode.Value)
						same, same_error := types_equal(f.artifact, result.type, expected)
						testing.expect_value(t, same_error, Error.None)
						testing.expect(t, same)
					}
					retained_builtin_test_destroy(&f)
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
