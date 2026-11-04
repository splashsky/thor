package semantic

import "core:testing"

// Reference: m3builtin_generic_record_count.
@(test)
retained_builtin_generic_record_count_requires_completed_instance :: proc(t: ^testing.T) {
	for complete in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
		exact, _ := retained_store_exact(data, 0, exact_test_int("3"))
		args := [?]Retained_Operand{{mode = .Type, type = integer}, {mode = .Constant, type = integer, exact = exact}}
		instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
		if complete {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			base, _ := retained_struct_type(f.artifact, members)
			_ = retained_generic_instance_complete(f.artifact, instance, base)
			instance, _ = artifact_alias(f.artifact, instance)
		}

		// Reference: m3builtin_generic_record_value.
		@(test)
		retained_builtin_generic_record_value_copies_selected_argument :: proc(t: ^testing.T) {
			for index in ([3]int{0, 1, 2}) {
				f: Retained_Builtin_Test
				if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				integer, _ := retained_typed_basic(f.artifact, .I32)
				owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
				exact, _ := retained_store_exact(data, 0, exact_test_int("3"))
				args := [?]Retained_Operand{{mode = .Type, type = integer}, {mode = .Constant, type = integer, exact = exact}}
				instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
				members, _ := artifact_scope(f.artifact, 0, .Block)
				base, _ := retained_struct_type(f.artifact, members)
				_ = retained_generic_instance_complete(f.artifact, instance, base)
				_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = instance})
				untyped, _ := retained_untyped_basic(f.artifact, .Integer)
				digits: [32]u8
				index_exact, _ := retained_store_exact(data, 0, exact_test_int(render_u64(u64(index), digits[:])))
				_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = index_exact})
				entries: [1]Builtin_Uncovered
				report := Uncovered_Report{builtins = entries[:]}
				result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value), &report)
				if index == 2 {
					testing.expect_value(t, error, Error.Uncovered_Construct)
				} else if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.type, integer)
					if index == 0 {
						testing.expect_value(t, result.mode, Addressing_Mode.Type)
					} else {
						testing.expect_value(t, result.mode, Addressing_Mode.Constant)
						testing.expect(t, result.exact != exact)
						testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "3")
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = instance})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Count), &report)
		if complete {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "2")
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
