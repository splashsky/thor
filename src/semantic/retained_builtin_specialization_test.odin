package semantic

import "core:testing"

// Reference: m3builtin_specialization_identical.
@(test)
retained_builtin_specialization_identical_is_false :: proc(t: ^testing.T) {
	for same in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		other, _ := retained_typed_basic(f.artifact, .I64)
		if same {other, _ = artifact_alias(f.artifact, integer)}
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = integer})
		_, _ = retained_universe_add(data, "y", .Type_Name, {mode = .Type, type = other})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Specialization_Of), &report)
		if same {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, false)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
