package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_utf16_cstring_variable and m3builtin_utf16_cstring_integer.
@(test)
retained_builtin_utf16_cstring_requires_constant_string :: proc(t: ^testing.T) {
	for variable in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, .String)
		operand := Retained_Operand{mode = .Variable, type = type}
		kind := Symbol_Kind.Variable
		if !variable {
			operand.mode = .Constant
			operand.type, _ = retained_untyped_basic(f.artifact, .Integer)
			operand.exact, _ = retained_store_exact(data, 0, exact_test_int("123"))
			kind = .Constant
		}
		_, _ = retained_universe_add(data, "x", kind, operand)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Constant_UTF16_CString), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "'constant_utf16_cstring' expected a constant string value, got x of type string" if variable else
				            "'constant_utf16_cstring' expected a constant string value, got x of type untyped integer"
				testing.expect_value(t, messages[0].message, expected)
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
