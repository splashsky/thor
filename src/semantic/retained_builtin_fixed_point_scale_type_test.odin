package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_fixed_point_scale_variable and m3builtin_fixed_point_scale_boolean.
@(test)
retained_builtin_fixed_point_requires_constant_integer_scale :: proc(t: ^testing.T) {
	for variable in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, .I32)
		for name in ([2]string{"x", "y"}) {
			_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
		}
		scale := Retained_Operand{mode = .Variable, type = type}
		kind := Symbol_Kind.Variable
		id := Builtin_Kind.Intrinsic_Fixed_Point_Mul
		if !variable {
			scale.mode = .Constant
			scale.type, _ = retained_untyped_basic(f.artifact, .Bool)
			scale.exact, _ = retained_store_exact(data, 0, exact_bool(true))
			kind = .Constant
			id = .Intrinsic_Fixed_Point_Div_Sat
		}
		_, _ = retained_universe_add(data, "z", kind, scale)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(id), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "Expected a constant integer for the scale in 'fixed_point_mul'" if variable else
				            "Expected a constant integer for the scale in 'fixed_point_div_sat'"
				testing.expect_value(t, messages[0].message, expected)
				testing.expect_value(t, messages[0].primary, source.Span{1, 6, 7})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
