package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_intrinsic_trap and m3builtin_intrinsic_trap_arity.
@(test)
retained_builtin_trap_checks_arity :: proc(t: ^testing.T) {
	for text in ([2]string{"L()", "L(x)"}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, text, .Identifier) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		diagnostic_text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = diagnostic_text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Trap), &report)
		if testing.expect_value(t, error, Error.None) {
			if text == "L()" {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "Too many arguments for 'L', expected 0, got 1")
					testing.expect_value(t, messages[0].primary, source.Span{1, 3, 3})
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
