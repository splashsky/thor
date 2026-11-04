package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_simd_shift.
@(test)
retained_builtin_simd_shift_checks_vector_counts :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, count_kind: target.Basic_Kind, count: u64, scalar, valid: bool}{
		{.Intrinsic_SIMD_Shl, .U16, 4, false, true},
		{.Intrinsic_SIMD_Shr, .U16, 4, false, true},
		{.Intrinsic_SIMD_Shl, .I16, 4, false, false},
		{.Intrinsic_SIMD_Shl, .U16, 8, false, false},
		{.Intrinsic_SIMD_Shl, .U16, 4, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .I32)
		element, _ = artifact_distinct(f.artifact, element)
		values, _ := retained_simd_type(f.artifact, element, 4)
		count_element, _ := retained_typed_basic(f.artifact, example.count_kind)
		count_element, _ = artifact_distinct(f.artifact, count_element)
		counts := count_element
		if !example.scalar {counts, _ = retained_simd_type(f.artifact, count_element, example.count)}
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = values})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = counts})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(example.kind), &report)
		if example.valid {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, values)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
