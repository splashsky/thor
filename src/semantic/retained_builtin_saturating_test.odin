package semantic

import "../diagnostic"
import "../target"
import "core:testing"

// Reference: m3builtin_saturating and m3builtin_saturating_bad.
@(test)
retained_builtin_saturating_checks_operand_types :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Saturating_Add, .Intrinsic_Saturating_Sub}) {
		for basic in ([?]target.Basic_Kind{.I32, .F32}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			type, _ := retained_typed_basic(f.artifact, basic)
			for name in ([2]string{"x", "y"}) {
				_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
			}
			input := retained_builtin_test_input(&f)
			messages: [1]diagnostic.Message
			text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			report: Uncovered_Report
			result, error := check_retained_builtin(input, Builtin_ID(kind), &report)
			if testing.expect_value(t, error, Error.None) {
				if basic == .I32 {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
					testing.expect_value(t, result.type, type)
					testing.expect_value(t, sink.message_count, 0)
				} else {
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					if testing.expect_value(t, sink.message_count, 1) {
						message := "Expected an integer for 'saturating_add', got f32" if kind == .Intrinsic_Saturating_Add else "Expected an integer for 'saturating_sub', got f32"
						testing.expect_value(t, messages[0].message, message)
					}
				}
			}
			retained_builtin_test_destroy(&f)
		}
	}
}
