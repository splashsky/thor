package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_intrinsic_trap, m3builtin_intrinsic_trap_arity,
// m3builtin_unreachable and m3builtin_unreachable_arity.
@(test)
retained_builtin_diverging_checks_arity :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, text: string}{
		{.Intrinsic_Trap, "L()"}, {.Intrinsic_Trap, "L(x)"},
		{.Unreachable, "L()"}, {.Unreachable, "L(x)"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, example.text, .Identifier) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		diagnostic_text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = diagnostic_text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.text == "L()" {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Trap if example.kind == .Intrinsic_Trap else Retained_Intrinsic_Effect.Unreachable)
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "Too many arguments for 'L', expected 0, got 1")
					testing.expect_value(t, messages[0].primary, source.Span{1, 3, 3})
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
