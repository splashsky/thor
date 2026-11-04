package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_cycle_frequency_target and its wrapped variant.
@(test)
retained_builtin_cycle_frequency_checks_target_before_result :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L()", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	uncovered: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = uncovered[:]}
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter_Frequency), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "'read_cycle_counter_frequency' is only allowed on arm64 targets")
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 3})
		}
		input.diagnostics = nil
		_, without_sink := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter_Frequency), &report)
		testing.expect_value(t, without_sink, Error.Uncovered_Construct)
		input.description.architecture = "arm64"
		_, invalid_target := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter_Frequency), &report)
		testing.expect_value(t, invalid_target, Error.Invalid_Value)
	}
}

@(test)
retained_builtin_cycle_frequency_checks_arity_first :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter_Frequency), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Too many arguments for 'L', expected 0, got 1")
			testing.expect_value(t, messages[0].primary, source.Span{1, 3, 3})
		}
	}
}
