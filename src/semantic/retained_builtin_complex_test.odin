package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_complex.
@(test)
retained_builtin_complex_constant_and_runtime :: proc(t: ^testing.T) {
	for runtime in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_offset_test_make(t, &f, false) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		i8_type, _ := retained_typed_basic(f.artifact, .I8)
		i16_type, _ := retained_typed_basic(f.artifact, .I16)
		float, _ := retained_typed_basic(f.artifact, .F64)
		untyped, _ := retained_untyped_basic(f.artifact, .Integer)
		complex, _ := retained_typed_basic(f.artifact, .Complex128)
		hint, _ := artifact_distinct(f.artifact, complex)
		three, _ := retained_store_exact(data, 0, exact_test_int("3"))
		four, _ := retained_store_exact(data, 0, exact_test_int("4"))
		x := Retained_Operand{mode = .Constant, type = i8_type, exact = three}
		y := Retained_Operand{mode = .Constant, type = i16_type, exact = four}
		if runtime {
			x = {mode = .Variable, type = float}
			y = {mode = .Constant, type = untyped, exact = four}
		}
		_, _ = retained_universe_add(data, "x", .Variable if runtime else .Constant, x)
		_, _ = retained_universe_add(data, "y", .Constant, y)
		input := retained_builtin_test_input(&f)
		if runtime {input.expected_type = hint}
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Complex), &report)
		if testing.expect_value(t, error, Error.None) {
			if runtime {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, hint)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				basic, _ := retained_basic_info(f.artifact, result.type)
				testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Complex)
				value := data.values[int(result.exact) - 1].value
				testing.expect_value(t, value.kind, Exact_Kind.Complex)
				testing.expect_value(t, value.components[0].float, f64(3))
				testing.expect_value(t, value.components[1].float, f64(4))
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_complex_arity.
@(test)
retained_builtin_complex_reports_arity :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Complex), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Too few arguments for 'L', expected 2, got 1")
			testing.expect_value(t, messages[0].primary, source.Span{1, 3, 3})
		}
	}
}
