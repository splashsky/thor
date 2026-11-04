package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_simd_indices and m3builtin_simd_indices_wrapped.
@(test)
retained_builtin_simd_indices_numeric_type :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, as_type, vector, accepted: bool}{
		{.I32, true, true, true},
		{.F32, true, true, true},
		{.Bool, true, true, false},
		{.I32, false, true, false},
		{.I32, true, false, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.kind)
		if example.vector {type, _ = retained_simd_type(f.artifact, type, 4)}
		kind, mode := Symbol_Kind.Variable, Addressing_Mode.Variable
		if example.as_type {kind, mode = .Type_Name, .Type}
		_, add_error := retained_universe_add(data, "x", kind, {mode = mode, type = type})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Indices), &report)
		if example.accepted {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, type)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
