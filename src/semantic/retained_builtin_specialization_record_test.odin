package semantic

import "core:testing"

// Reference: m3builtin_specialization_record.
@(test)
retained_builtin_specialization_matches_completed_record_template :: proc(t: ^testing.T) {
	for example in ([3]struct {complete, same_owner: bool}{{true, true}, {false, true}, {true, false}}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
		args := [?]Retained_Operand{{mode = .Type, type = integer}}
		instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
		if example.complete {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			base, _ := retained_struct_type(f.artifact, members)
			_ = retained_generic_instance_complete(f.artifact, instance, base)
			instance, _ = artifact_alias(f.artifact, instance)
		}
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = instance})
		pattern_owner := owner
		if !example.same_owner {pattern_owner, _ = artifact_symbol(f.artifact, "Other", f.scope, .Constant, 0, false, {})}
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Generic_Record, generic_record_owner = pattern_owner})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Specialization_Of), &report)
		if example.complete && example.same_owner {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, true)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
