package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_fixed_point_wide_scale_zero and m3builtin_fixed_point_wide_scale_large.
@(test)
retained_builtin_fixed_point_reports_invalid_wide_scales :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, scale, message: string}{
		{.Intrinsic_Fixed_Point_Mul, "0", "Scale parameter in 'fixed_point_mul' must be positive, got 0"},
		{.Intrinsic_Fixed_Point_Div, "65", "Scale parameter in 'fixed_point_div' is larger than the base integer bit width, got 65, expected a maximum of 64"},
		{.Intrinsic_Fixed_Point_Mul_Sat, "-1", "Scale parameter in 'fixed_point_mul_sat' must be positive, got -1"},
		{.Intrinsic_Fixed_Point_Div_Sat, "65", "Scale parameter in 'fixed_point_div_sat' is larger than the base integer bit width, got 65, expected a maximum of 64"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, .I64)
		for name in ([2]string{"x", "y"}) {
			_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
		}
		untyped, _ := retained_untyped_basic(f.artifact, .Integer)
		exact, _ := retained_store_exact(data, 0, exact_test_int(example.scale))
		_, _ = retained_universe_add(data, "z", .Constant, {mode = .Constant, type = untyped, exact = exact})
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 6, 7})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
