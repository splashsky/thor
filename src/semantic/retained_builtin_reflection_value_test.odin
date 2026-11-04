package semantic

import "core:testing"

// Reference: m3builtin_reflection_typeid_values and its wrapped variant.
@(test)
retained_builtin_reflection_accepts_typeid_representations :: proc(t: ^testing.T) {
	for legacy in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		pkg, _ := artifact_scope(f.artifact, f.scope, .Package)
		scope, _ := artifact_scope(f.artifact, pkg, .Procedure)
		runtime, _ := artifact_scope(f.artifact, f.scope, .Package)
		members, _ := artifact_scope(f.artifact, runtime, .Block)
		info_type, _ := retained_struct_type(f.artifact, members)
		_, _ = artifact_symbol(f.artifact, "Type_Info", runtime, .Type_Name, info_type, false, {})
		typeid_type, _ := retained_typed_basic(f.artifact, .Typeid)
		if legacy {typeid_type, _ = artifact_type(f.artifact, .Typeid)}
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = typeid_type})
		input := retained_builtin_test_input(&f)
		input.scope, input.runtime_scope = scope, runtime
		uncovered: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = uncovered[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Type_Info_Of), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			expected, _ := artifact_pointer(f.artifact, info_type)
			equal, equal_error := types_equal(f.artifact, result.type, expected)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, equal)
		}
		retained_builtin_test_destroy(&f)
	}
}
