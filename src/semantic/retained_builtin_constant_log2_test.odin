package semantic

import "../diagnostic"
import "core:testing"

// Reference: m3builtin_constant_log2 and m3builtin_constant_log2_variable.
@(test)
retained_builtin_constant_log2_counts_magnitude_bits :: proc(t: ^testing.T) {
	for example in ([?]struct {value, result: string, variable: bool}{
		{"0", "-1", false}, {"1", "0", false}, {"-8", "3", false},
		{"1606938044258990275541962092341162602522202993782792835301376", "200", false},
		{"7", "", true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		exact, _ := retained_store_exact(data, 0, exact_test_int(example.value))
		mode := Addressing_Mode.Variable if example.variable else Addressing_Mode.Constant
		kind := Symbol_Kind.Variable if example.variable else Symbol_Kind.Constant
		_, _ = retained_universe_add(data, "x", kind, {mode = mode, type = integer, exact = exact})
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Constant_Log2), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.variable {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "Expected a constant integer for 'constant_log2'")
				}
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, example.result)
				testing.expect_value(t, sink.message_count, 0)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
