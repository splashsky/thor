package semantic

import "core:testing"

// Reference: m3builtin_generic_record_distinct and its wrapped form.
@(test)
retained_builtin_generic_record_queries_follow_distinct_wrappers :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Type_Polymorphic_Record_Parameter_Count, .Intrinsic_Type_Polymorphic_Record_Parameter_Value}) {
		f: Retained_Builtin_Test
		count := 0 if kind == .Intrinsic_Type_Polymorphic_Record_Parameter_Count else 1
		if !retained_builtin_simd_test_make(t, &f, count) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
		args := [1]Retained_Operand{{mode = .Type, type = integer}}
		instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
		members, _ := artifact_scope(f.artifact, 0, .Block)
		base, _ := retained_struct_type(f.artifact, members)
		_ = retained_generic_instance_complete(f.artifact, instance, base)
		wrapper, _ := artifact_distinct(f.artifact, instance)
		wrapper, _ = artifact_distinct(f.artifact, wrapper)
		wrapper, _ = artifact_alias(f.artifact, wrapper)
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = wrapper})
		if count == 1 {
			untyped, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int("0"))
			_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = exact})
		}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
		if testing.expect_value(t, error, Error.None) {
			if count == 0 {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "1")
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Type)
				testing.expect_value(t, result.type, integer)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
