package semantic

import "../diagnostic"
import "core:testing"

// Reference: m3runtime_expect and its wrapped and nonconstant variants.
@(test)
retained_builtin_expect_checks_values :: proc(t: ^testing.T) {
	for example in ([?]struct {untyped, constant, invalid_expected: bool}{
		{false, false, false}, {true, false, false}, {true, true, false}, {false, false, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_offset_test_make(t, &f, false) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, .Bool)
		untyped, _ := retained_untyped_basic(f.artifact, .Bool)
		if example.untyped {type = untyped}
		first, _ := retained_store_exact(data, 0, exact_bool(true))
		second, _ := retained_store_exact(data, 0, exact_bool(false))
		mode := Addressing_Mode.Value
		if example.constant {mode = .Constant}
		_, _ = retained_universe_add(data, "x", .Variable, {mode = mode, type = type, exact = first if example.constant else 0})
		expected_mode := Addressing_Mode.Constant
		if example.invalid_expected {expected_mode = .Value}
		_, _ = retained_universe_add(data, "y", .Variable, {mode = expected_mode, type = untyped, exact = second if !example.invalid_expected else 0})
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Expect), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.type, type)
			testing.expect_value(t, result.mode, mode)
			if example.constant {testing.expect_value(t, result.exact, first)}
			if example.invalid_expected {
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "Second argument to 'expect' must be constant as it is the expected value")
				}
			} else {
				testing.expect_value(t, sink.message_count, 0)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
