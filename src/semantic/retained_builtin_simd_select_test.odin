package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_simd_select and m3builtin_simd_select_wrapped.
@(test)
retained_builtin_simd_select_checks_mask_and_result_types :: proc(t: ^testing.T) {
	for example in ([?]struct {mask: target.Basic_Kind, lanes: u64, mismatch, accepted: bool}{
		{.I8, 4, false, true},
		{.Bool, 4, false, true},
		{.F32, 4, false, false},
		{.I8, 2, false, false},
		{.I8, 4, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		mask_element, _ := retained_typed_basic(f.artifact, example.mask)
		mask, _ := retained_simd_type(f.artifact, mask_element, example.lanes)
		result_element, _ := retained_typed_basic(f.artifact, .F64)
		result_type, _ := retained_simd_type(f.artifact, result_element, 4)
		other_type := result_type
		if example.mismatch {
			other_element, _ := retained_typed_basic(f.artifact, .I64)
			other_type, _ = retained_simd_type(f.artifact, other_element, 4)
		}
		for item in ([?]struct {name: string, type: Type_ID}{{"x", mask}, {"y", result_type}, {"z", other_type}}) {
			_, error := retained_universe_add(data, item.name, .Variable, {mode = .Variable, type = item.type})
			if !testing.expect_value(t, error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Select), &report)
		if example.accepted {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, result_type)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
