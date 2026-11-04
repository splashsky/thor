package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_read_cycle_counter, its wrapped form and arity case.
@(test)
retained_builtin_read_cycle_counter_checks_result_and_arity :: proc(t: ^testing.T) {
	for text in ([?]string{"L()", "L(x)"}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, text, .Identifier) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		i64_type, _ := retained_typed_basic(data.artifact, .I64)
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		message_text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter), &report)
		if testing.expect_value(t, error, Error.None) {
			if text == "L()" {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				same, same_error := types_equal(f.artifact, result.type, i64_type)
				testing.expect_value(t, same_error, Error.None)
				testing.expect(t, same)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Read_Cycle_Counter)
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
