package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_simd_bit_xor and m3builtin_simd_bitwise.
@(test)
retained_builtin_simd_bit_xor_checks_vectors :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_SIMD_Bit_Xor, .Intrinsic_SIMD_Bit_And, .Intrinsic_SIMD_Bit_Or, .Intrinsic_SIMD_Bit_And_Not}) {
		for example in ([?]struct {kind: target.Basic_Kind, named, valid: bool}{
			{.U16, true, true}, {.Bool, false, true}, {.F32, false, false},
		}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			element, _ := retained_typed_basic(f.artifact, example.kind)
			if example.named {element, _ = artifact_distinct(f.artifact, element)}
			vector, _ := retained_simd_type(f.artifact, element, 4)
			for name in ([2]string{"x", "y"}) {
				_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = vector})
			}
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
			if example.valid {
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
					testing.expect_value(t, result.type, vector)
				}
			} else {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}
